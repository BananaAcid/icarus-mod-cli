<%@ Page Language="C#" %>
<%@ Import Namespace="System.IO" %>
<%@ Import Namespace="System.Linq" %>
<%@ Import Namespace="System.Net" %>
<%@ Import Namespace="System.Globalization" %>
<%@ Import Namespace="System.Collections" %>
<%@ Import Namespace="System.Collections.Generic" %>
<%@ Import Namespace="System.Text.RegularExpressions" %>
<%@ Import Namespace="System.Web.Script.Serialization" %>
<%@ Import Namespace="System.Diagnostics" %>
<%@ Import Namespace="System.Net.Sockets" %>
<%@ Import Namespace="System.Net.NetworkInformation" %>

<script runat="server">
    // Neueste News-Events seitenweise (neueste zuerst). Es werden mehrere geholt, weil
    // Hotfixe/News zwischen den woechentlichen Updates liegen koennen: die Seite zeigt
    // dann das letzte Wochen-Update oben und die neueren Eintraege als Kartenstapel darunter.
    private const string SteamNewsUrl = "https://store.steampowered.com/events/ajaxgetpartnereventspageable/?clan_accountid=38036764&appid=1149460&offset=0&count=20&lang_list=1_0&origin=https%3A%2F%2Fstore.steampowered.com";
    private const string NewsPageBase = "https://store.steampowered.com/news/app/1149460/view/";
    private const string ClanImageBase = "https://clan.akamai.steamstatic.com/images/";
    private const string ClanId = "38036764";
    private const string CacheKey = "IcarusLatestNews_v4";
    private static readonly Regex WeekUpdateRegex = new Regex(@"\bWeek\s+\d+\b", RegexOptions.IgnoreCase | RegexOptions.Compiled);

    // Downloads liegen ausschliesslich in diesem Unterordner neben der Seite. Dadurch
    // listet die Seite nie Dateien, die zufaellig daneben liegen (web.config, Quellen, ...).
    // Die erlaubten Endungen muessen mit downloads/web.config uebereinstimmen.
    private const string DownloadsFolder = "downloads";
    private static readonly string[] DownloadExtensions = { ".zip", ".7z", ".EXMODZ", ".MODPACKZ", ".MODPACK7z", ".MODPAK7z", ".MODPAKZ" };
    private static readonly string[] ReadmeExtensions = { ".txt", ".md" };
    private const long MaxReadmeBytes = 512 * 1024;

    // Monats-Kuerzel sind Uebersetzungsschluessel (die aktuellen Texte sind die Keys).
    private static readonly string[] MonthKeys =
        { "Jan.", "Feb.", "März", "Apr.", "Mai", "Juni", "Juli", "Aug.", "Sep.", "Okt.", "Nov.", "Dez." };

    // ---------------------------------------------------------------------
    // Sprachen / Uebersetzungen: lang/<code>.json, Schluessel sind die aktuell
    // sichtbaren deutschen Texte (der Installationsblock nutzt den kurzen
    // Schluessel "install_block"). Faellt auf Britisch-Englisch (en-GB) zurueck.
    // Eigene Fehlermeldungen kommen aus den JSON-Dateien; rohe .NET-/System-
    // fehlermeldungen werden weder uebersetzt noch an Besucher ausgegeben.
    // ---------------------------------------------------------------------
    private const string LangFolder = "lang";
    private const string DefaultLanguage = "en-GB";
    private const string LanguageCookieName = "imc_lang";

    private string _lang = DefaultLanguage;
    private CultureInfo _culture = CultureInfo.GetCultureInfo("en-GB");
    private Dictionary<string, string> _strings = new Dictionary<string, string>();

    // Unterstuetzte Sprachen: de, en-US, en-GB, fr, es. Alles andere (auch "en"
    // ohne Region) wird auf Britisch-Englisch abgebildet; Unbekanntes -> null.
    private static string MatchSupportedLanguage(string tag)
    {
        if (string.IsNullOrEmpty(tag)) return null;
        string t = tag.Trim().ToLowerInvariant().Replace('_', '-');
        if (t == "*") return DefaultLanguage;

        string[] parts = t.Split('-');
        switch (parts[0])
        {
            case "de": return "de";
            case "fr": return "fr";
            case "es": return "es";
            case "en":
                for (int i = 1; i < parts.Length; i++)
                {
                    if (parts[i] == "us") return "en-US";
                }
                return "en-GB";
            default:
                return null;
        }
    }

    private static string CultureNameFor(string lang)
    {
        switch (lang)
        {
            case "de": return "de-DE";
            case "en-US": return "en-US";
            case "en-GB": return "en-GB";
            case "fr": return "fr-FR";
            case "es": return "es-ES";
            default: return "en-GB";
        }
    }

    // Schreibt die gewaehlte Sprache in ein sicheres Cookie (nur HTTPS, kein JS-Zugriff).
    // Nur fuer echte Seitenaufrufe, nie fuer die JSON-Statusantwort (?serverstatus=1).
    private void SetLanguageCookie(string lang)
    {
        var cookie = new HttpCookie(LanguageCookieName, lang);
        cookie.Path = "/";
        cookie.HttpOnly = true;
        cookie.Secure = true;
        cookie.SameSite = System.Web.SameSiteMode.Lax;
        cookie.Expires = DateTime.UtcNow.AddYears(1);
        Response.Cookies.Set(cookie);
    }

    // ?lang= (leer) entfernt das Cookie; danach gilt wieder die automatische Erkennung.
    private void ClearLanguageCookie()
    {
        var cookie = new HttpCookie(LanguageCookieName, "");
        cookie.Path = "/";
        cookie.HttpOnly = true;
        cookie.Secure = true;
        cookie.SameSite = System.Web.SameSiteMode.Lax;
        cookie.Expires = DateTime.UtcNow.AddYears(-1);
        Response.Cookies.Set(cookie);
    }

    // Sprachwahl: ?lang=<code> (auch en_US/en_GB/... oder leer zum Loeschen) > Cookie
    // > Accept-Language (q-Gewichtung, Header-Reihenfolge als Tiebreak) > en-GB.
    // ?lang=<code> speichert die Sprache im sicheren Cookie; es ueberschreibt damit die
    // automatische Browser-Erkennung. ?lang= leert das Cookie wieder.
    private string ResolveLanguage(bool persistCookie)
    {
        bool cookieCleared = false;
        if (Request.QueryString["lang"] != null)
        {
            string requested = (Request.QueryString["lang"] ?? "").Trim();
            if (requested.Length == 0)
            {
                if (persistCookie) ClearLanguageCookie();
                cookieCleared = true;
            }
            else
            {
                string forced = MatchSupportedLanguage(requested);
                if (forced != null)
                {
                    if (persistCookie) SetLanguageCookie(forced);
                    return forced;
                }
            }
        }

        if (!cookieCleared)
        {
            var savedCookie = Request.Cookies[LanguageCookieName];
            string saved = savedCookie == null ? null : MatchSupportedLanguage(savedCookie.Value);
            if (saved != null) return saved;
        }

        string header = Request.Headers["Accept-Language"];
        if (!string.IsNullOrEmpty(header))
        {
            var entries = new List<KeyValuePair<double, string>>();
            foreach (string raw in header.Split(','))
            {
                string part = raw.Trim();
                if (part.Length == 0) continue;

                string[] segments = part.Split(';');
                string tag = segments[0].Trim();
                if (tag.Length == 0) continue;

                double q = 1.0;
                bool valid = true;
                for (int i = 1; i < segments.Length; i++)
                {
                    string p = segments[i].Trim();
                    if (p.StartsWith("q=", StringComparison.OrdinalIgnoreCase))
                    {
                        double parsed;
                        if (double.TryParse(p.Substring(2), NumberStyles.Float, CultureInfo.InvariantCulture, out parsed))
                            q = parsed;
                        else
                            valid = false;
                    }
                }
                if (!valid || double.IsNaN(q) || q <= 0) continue;
                entries.Add(new KeyValuePair<double, string>(q, tag));
            }

            foreach (var pref in entries
                .Select((e, i) => new { Q = e.Key, Tag = e.Value, Index = i })
                .OrderByDescending(x => x.Q)
                .ThenBy(x => x.Index))
            {
                string match = MatchSupportedLanguage(pref.Tag);
                if (match != null) return match;
            }
        }

        return DefaultLanguage;
    }

    private void InitializeLanguage(bool persistCookie)
    {
        _lang = ResolveLanguage(persistCookie);
        _culture = CultureInfo.GetCultureInfo(CultureNameFor(_lang));
        var thread = System.Threading.Thread.CurrentThread;
        thread.CurrentCulture = _culture;
        thread.CurrentUICulture = _culture;

        // Ausgewaehlte Sprache ueber en-GB laden: fehlende Keys -> Englisch -> Key selbst.
        var merged = new Dictionary<string, string>(LoadLanguageFile(DefaultLanguage), StringComparer.Ordinal);
        if (_lang != DefaultLanguage)
        {
            foreach (var kv in LoadLanguageFile(_lang)) merged[kv.Key] = kv.Value;
        }
        _strings = merged;
    }

    // Liest lang/<code>.json (nur Werte mit String-Typ). Eine fehlende/kaputte Datei
    // liefert ein leeres Dictionary (Aufrufer faellt auf en-GB bzw. den Key zurueck).
    private Dictionary<string, string> LoadLanguageFile(string lang)
    {
        string cacheKey = "DlPageLang_" + lang;
        var cached = HttpRuntime.Cache[cacheKey] as Dictionary<string, string>;
        if (cached != null) return cached;

        var dict = new Dictionary<string, string>(StringComparer.Ordinal);
        string path = null;
        bool exists = false;
        try
        {
            path = Path.Combine(Server.MapPath("~/" + LangFolder), lang + ".json");
            if (File.Exists(path))
            {
                exists = true;
                string json = File.ReadAllText(path, System.Text.Encoding.UTF8);
                var serializer = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
                var map = serializer.DeserializeObject(json) as Dictionary<string, object>;
                if (map != null)
                {
                    foreach (var kv in map)
                    {
                        var value = kv.Value as string;
                        if (kv.Key != null && value != null) dict[kv.Key] = value;
                    }
                }
            }
        }
        catch
        {
            // Fehler still behandeln; rohe .NET-/Systemfehler werden nicht angezeigt.
        }

        if (exists)
        {
            // Solange die Datei unveraendert ist cachen; ein Upload invalidiert sofort.
            try
            {
                HttpRuntime.Cache.Insert(cacheKey, dict, new System.Web.Caching.CacheDependency(path),
                    System.Web.Caching.Cache.NoAbsoluteExpiration, System.Web.Caching.Cache.NoSlidingExpiration);
            }
            catch
            {
                HttpRuntime.Cache.Insert(cacheKey, dict, null, DateTime.UtcNow.AddMinutes(10),
                    System.Web.Caching.Cache.NoSlidingExpiration);
            }
        }
        else
        {
            // Datei fehlt (noch): kurz cachen, damit ein spaeterer Upload bald wirkt.
            HttpRuntime.Cache.Insert(cacheKey, dict, null, DateTime.UtcNow.AddSeconds(30),
                System.Web.Caching.Cache.NoSlidingExpiration);
        }

        return dict;
    }

    private string T(string key)
    {
        string value;
        if (_strings != null && _strings.TryGetValue(key, out value) && value != null) return value;
        return key;
    }

    private string T(string key, params object[] args)
    {
        string value = T(key);
        try
        {
            return string.Format(CultureInfo.InvariantCulture, value, args);
        }
        catch (FormatException)
        {
            // Kaputtes Platzhalterformat in einer Uebersetzung -> Quelltext (Key) nutzen.
            try { return string.Format(CultureInfo.InvariantCulture, key, args); }
            catch (FormatException) { return value; }
        }
    }

    public class NewsItem
    {
        public bool Ok;
        public bool IsWeekUpdate;
        public int EventType;
        public string Title;
        public string Subtitle;
        public string ImageUrl;
        public string ImageSource;
        public string Url;
        public DateTime PostedUtc;
    }

    public class NewsFeed
    {
        public bool Ok;
        public List<NewsItem> Items = new List<NewsItem>();
        public int DefaultIndex;
    }

    // Holt die News (serverseitig, kein CORS-Problem) und cached sie.
    // Items: neueste zuerst, endend mit dem letzten Wochen-Update (DefaultIndex).
    // Ist das neueste Event bereits ein Wochen-Update, ist Items nur dieses eine.
    private NewsFeed GetLatestNews()
    {
        // Pro Sprache cachen, weil Steam-Untertitel sprachabhaengig geparst werden.
        string cacheKey = CacheKey + "_" + _lang;
        var cached = HttpRuntime.Cache[cacheKey] as NewsFeed;
        if (cached != null) return cached;

        NewsFeed feed;
        try
        {
            feed = FetchLatestNews();
        }
        catch
        {
            feed = new NewsFeed { Ok = false };
        }

        // Erfolg: 10 Minuten cachen. Fehler: nur 1 Minute, damit Steam nicht bei jedem Aufruf angefragt wird.
        HttpRuntime.Cache.Insert(
            cacheKey,
            feed,
            null,
            DateTime.UtcNow.AddMinutes(feed.Ok ? 10 : 1),
            System.Web.Caching.Cache.NoSlidingExpiration);

        return feed;
    }

    private NewsFeed FetchLatestNews()
    {
        // Steam verlangt TLS 1.2 (relevant für ältere .NET-Framework-Versionen)
        ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072;

        var req = (HttpWebRequest)WebRequest.Create(SteamNewsUrl);
        req.UserAgent = "Mozilla/5.0 (compatible; IcarusModPage/1.0)";
        req.Timeout = 10000;
        req.ReadWriteTimeout = 10000;

        string json;
        using (var resp = (HttpWebResponse)req.GetResponse())
        using (var reader = new StreamReader(resp.GetResponseStream(), System.Text.Encoding.UTF8))
        {
            json = reader.ReadToEnd();
        }

        var serializer = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
        var root = serializer.DeserializeObject(json) as Dictionary<string, object>;
        if (root == null) return new NewsFeed { Ok = false };

        var events = JGet(root, "events") as IList;
        if (events == null || events.Count == 0) return new NewsFeed { Ok = false };

        // Neueste zuerst, versteckte Eintraege ueberspringen.
        var raw = new List<Dictionary<string, object>>();
        foreach (var e in events)
        {
            var d = e as Dictionary<string, object>;
            if (d == null) continue;
            if (ToLong(JGet(d, "hidden")) != 0) continue;
            raw.Add(d);
        }
        if (raw.Count == 0) return new NewsFeed { Ok = false };
        raw.Sort((a, b) => ToLong(JGet(b, "rtime32_start_time")).CompareTo(ToLong(JGet(a, "rtime32_start_time"))));

        var items = new List<NewsItem>();
        int weekIndex = -1;
        foreach (var d in raw)
        {
            NewsItem item = ParseNewsItem(serializer, d);
            if (!item.Ok) continue;
            if (weekIndex < 0 && item.IsWeekUpdate) weekIndex = items.Count;
            items.Add(item);
        }
        if (items.Count == 0) return new NewsFeed { Ok = false };

        // Neueste bis einschliesslich des letzten Wochen-Updates zeigen; ohne Wochen-Update nur das neueste.
        int last = weekIndex >= 0 ? weekIndex : 0;
        var feed = new NewsFeed { Ok = true };
        feed.Items = items.GetRange(0, last + 1);
        feed.DefaultIndex = feed.Items.Count - 1;
        return feed;
    }

    private NewsItem ParseNewsItem(JavaScriptSerializer serializer, Dictionary<string, object> latest)
    {
        string gid = Convert.ToString(JGet(latest, "gid"));
        if (string.IsNullOrEmpty(gid)) return new NewsItem { Ok = false };

        var announcement = JGet(latest, "announcement_body") as Dictionary<string, object>;

        // Titel
        string title = JGet(latest, "event_name") as string;
        if (string.IsNullOrEmpty(title) && announcement != null)
            title = JGet(announcement, "headline") as string;

        // jsondata ist selbst ein JSON-String
        Dictionary<string, object> meta = null;
        string metaJson = JGet(latest, "jsondata") as string;
        if (!string.IsNullOrEmpty(metaJson))
        {
            try { meta = serializer.DeserializeObject(metaJson) as Dictionary<string, object>; }
            catch { meta = null; }
        }

        // Steam liefert nur Englisch (Index 0) und Deutsch (Index 1): Deutsch nur fuer die
        // deutsche Seite bevorzugen, alle anderen Sprachen nutzen Englisch.
        int steamLang = _lang == "de" ? 1 : 0;

        // Untertitel (Seitensprache bevorzugt, sonst die andere vorhandene), Fallback: Summary
        string subtitle = null;
        if (meta != null)
        {
            subtitle = PickLocalized(meta, "localized_subtitle", steamLang)
                ?? PickLocalized(meta, "localized_summary", steamLang);
        }

        // Bild 1: Capsule-Bild des Events (wechselt jede Woche), als 400x225-Variante wie im Steam-Hub
        string imageUrl = null;
        string imageSource = "none";
        if (meta != null)
        {
            string capsule = PickLocalized(meta, "localized_capsule_image", steamLang);
            if (!string.IsNullOrEmpty(capsule))
            {
                string sized = WithSize(capsule, "400x225");
                if (sized != null)
                {
                    imageUrl = ClanImageBase + ClanId + "/" + sized;
                    imageSource = "capsule";
                }
            }
        }

        // Bild 2 (Fallback): erstes [img] aus dem Beitragstext
        if (imageUrl == null && announcement != null)
        {
            string body = JGet(announcement, "body") as string;
            if (!string.IsNullOrEmpty(body))
            {
                var m = Regex.Match(body, @"\[img[^\]]*\]\s*([^\[\s]+)\s*\[/img\]", RegexOptions.IgnoreCase);
                if (m.Success)
                {
                    imageUrl = NormalizeImageUrl(m.Groups[1].Value);
                    if (imageUrl != null) imageSource = "body";
                }
            }
        }

        // Bild 3 (Fallback): Titelbild des Events
        if (imageUrl == null && meta != null)
        {
            string titleImage = PickLocalized(meta, "localized_title_image", steamLang);
            if (!string.IsNullOrEmpty(titleImage) && Regex.IsMatch(titleImage, @"^[0-9a-fA-F]+\.[A-Za-z]+$"))
            {
                imageUrl = ClanImageBase + ClanId + "/" + titleImage;
                imageSource = "title";
            }
        }

        long startTime = ToLong(JGet(latest, "rtime32_start_time"));
        int eventType = (int)ToLong(JGet(latest, "event_type"));
        string displayTitle = title ?? "Icarus News";
        return new NewsItem
        {
            Ok = true,
            EventType = eventType,
            IsWeekUpdate = (eventType == 13 || eventType == 14) && WeekUpdateRegex.IsMatch(displayTitle),
            Title = displayTitle,
            Subtitle = subtitle,
            ImageUrl = imageUrl,
            ImageSource = imageSource,
            Url = NewsPageBase + gid,
            PostedUtc = new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc).AddSeconds(startTime)
        };
    }

    private static object JGet(Dictionary<string, object> d, string key)
    {
        object value;
        return d.TryGetValue(key, out value) ? value : null;
    }

    private static long ToLong(object o)
    {
        return o == null ? 0 : Convert.ToInt64(o);
    }

    // Steam liefert Arrays pro Sprache: Index 0 = Englisch, Index 1 = Deutsch
    private static string PickLocalized(Dictionary<string, object> d, string key, int preferred)
    {
        var list = JGet(d, key) as IList;
        if (list == null) return null;
        foreach (int i in new[] { preferred, 1 - preferred })
        {
            if (i >= 0 && i < list.Count)
            {
                var s = list[i] as string;
                if (!string.IsNullOrEmpty(s)) return s;
            }
        }
        return null;
    }

    // "abc123.jpg" -> "abc123_400x225.jpg" (nur bei erwartetem Dateinamen-Format)
    private static string WithSize(string fileName, string size)
    {
        var m = Regex.Match(fileName, @"^([0-9a-fA-F]+)\.([A-Za-z]+)$");
        if (!m.Success) return null;
        return m.Groups[1].Value + "_" + size + "." + m.Groups[2].Value;
    }

    private static string NormalizeImageUrl(string raw)
    {
        if (string.IsNullOrEmpty(raw)) return null;
        raw = raw.Trim();

        const string placeholder = "{STEAM_CLAN_IMAGE}";
        if (raw.StartsWith(placeholder, StringComparison.OrdinalIgnoreCase))
            return ClanImageBase + raw.Substring(placeholder.Length).TrimStart('/');

        if (raw.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
            return raw.Replace("steamstatic.com/images//", "steamstatic.com/images/");

        return null;
    }

    private string TagForType(int type)
    {
        switch (type)
        {
            case 12: return T("Kleines Update");
            case 13: return T("Update");
            case 14: return T("Großes Update");
            default: return T("News");
        }
    }

    // Unter 24 Stunden relativ ("vor 3 Stunden"), danach Datum wie im Steam-Hub ("19. Nov.")
    private string TimeLabel(DateTime utc)
    {
        var span = DateTime.UtcNow - utc;
        if (span.TotalMinutes < 1) return T("gerade eben");
        if (span.TotalMinutes < 60)
        {
            int m = (int)span.TotalMinutes;
            return T(m == 1 ? "vor {0} Minute" : "vor {0} Minuten", m);
        }
        if (span.TotalHours < 24)
        {
            int h = (int)span.TotalHours;
            return T(h == 1 ? "vor {0} Stunde" : "vor {0} Stunden", h);
        }

        var local = utc.ToLocalTime();
        string label = T("{0}. {1}", local.Day, T(MonthKeys[local.Month - 1]));
        if (local.Year != DateTime.Now.Year) label += " " + local.Year.ToString(CultureInfo.InvariantCulture);
        return label;
    }

    // Tooltip-Fallback (Server-Zeitzone); der Browser überschreibt ihn per JS mit seiner eigenen Zeitzone
    private string FullDate(DateTime utc)
    {
        return utc.ToLocalTime().ToString("f", _culture);
    }

    // ---------------------------------------------------------------------
    // Server-Status: läuft IcarusServer-Win64-Shipping.exe und ist der Server
    // beitretbar? Alles steht in dieser Datei, damit default.aspx allein auf
    // den Zielserver kopiert werden kann. Bei abweichenden Ports hier anpassen.
    // ---------------------------------------------------------------------
    private const string ServerHost = "icarus.zeugs.me";
    private const string ServerProcessName = "IcarusServer-Win64-Shipping";
    private const int ServerGamePort = 17777;
    private const int ServerQueryPort = 27015;
    private const int ServerQueryTimeoutMs = 500;
    // Etwas kürzer als das 10-Sekunden-Polling der Seite, damit jede Abfrage
    // frische Daten bekommt (und trotzdem nicht jeder Aufruf neu prüft).
    private const int ServerStatusCacheSeconds = 8;
    private const string ServerStatusCacheKey = "IcarusServerStatus_v1";

    public class ServerStatusInfo
    {
        public bool ProcessRunning;
        public bool Joinable;
        public bool QueryAnswered;
        public bool PortOpen;
        public string ServerName;
        public string MapName;
        public int Players = -1;
        public int MaxPlayers = -1;
    }

    public class ServerStatusView
    {
        public string CssClass;
        public string State;
        public string Title;
        public string Detail;
    }

    // Wird sowohl beim ersten Rendern als auch vom JSON-Endpunkt benutzt,
    // damit Anzeige und Polling nie auseinanderlaufen.
    private ServerStatusView BuildServerStatusView(ServerStatusInfo status)
    {
        var view = new ServerStatusView();

        if (!status.ProcessRunning)
        {
            view.CssClass = "is-offline";
            view.State = T("Offline");
            view.Title = T("Server offline");
            view.Detail = T("Derzeit läuft kein Icarus-Server.");
        }
        else if (status.Joinable)
        {
            view.CssClass = "is-online";
            view.State = T("Online");
            view.Title = T("Server online – Beitritt möglich");
            view.Detail = T("Der Server nimmt Verbindungen an.");
        }
        else
        {
            view.CssClass = "is-starting";
            view.State = T("Startet");
            view.Title = T("Server startet");
            view.Detail = T("Der Server läuft, nimmt aber noch keine Verbindungen an.");
        }

        // Zusatzinfos aus der Steam-Abfrage (Name, Karte, Spieler)
        var details = new List<string>();
        if (!string.IsNullOrEmpty(status.ServerName)) details.Add(status.ServerName);
        if (!string.IsNullOrEmpty(status.MapName)) details.Add(T("Karte: {0}", status.MapName));
        if (status.Players >= 0 && status.MaxPlayers > 0)
            details.Add(T("{0} / {1} Spieler", status.Players, status.MaxPlayers));
        if (details.Count > 0) view.Detail = string.Join(" · ", details);

        return view;
    }

    // Liefert /default.aspx?serverstatus=1 als kleines JSON fuer das 10-s-Polling.
    private bool _serverStatusRequest;

    protected override void OnLoad(EventArgs e)
    {
        // Sprache zuerst: auch der JSON-Status (serverstatus=1) ist lokalisiert.
        // Cookie nur bei echten Seitenaufrufen schreiben/loeschen, nie beim Status-Polling.
        bool isStatusRequest = Request.QueryString["serverstatus"] == "1";
        InitializeLanguage(!isStatusRequest);

        if (isStatusRequest)
        {
            _serverStatusRequest = true;
            WriteServerStatusJson();
            return;
        }

        base.OnLoad(e);
    }

    // Bei der JSON-Antwort darf die HTML-Seite nicht mehr gerendert werden
    // (vermeidet Response.End()/ThreadAbortException).
    protected override void Render(System.Web.UI.HtmlTextWriter writer)
    {
        if (_serverStatusRequest) return;
        base.Render(writer);
    }

    private void WriteServerStatusJson()
    {
        ServerStatusInfo status = GetServerStatus();
        ServerStatusView view = BuildServerStatusView(status);

        var payload = new Dictionary<string, object>();
        payload["className"] = view.CssClass;
        payload["state"] = view.State;
        payload["title"] = view.Title;
        payload["detail"] = view.Detail;
        payload["running"] = status.ProcessRunning;
        payload["joinable"] = status.Joinable;
        payload["players"] = status.Players;
        payload["maxPlayers"] = status.MaxPlayers;

        var serializer = new JavaScriptSerializer();
        Response.Clear();
        Response.ContentType = "application/json";
        Response.ContentEncoding = System.Text.Encoding.UTF8;
        Response.Cache.SetCacheability(HttpCacheability.NoCache);
        Response.Cache.SetNoStore();
        Response.Write(serializer.Serialize(payload));
        Response.Flush();
    }

    private ServerStatusInfo GetServerStatus()
    {
        ServerStatusInfo cached = HttpRuntime.Cache[ServerStatusCacheKey] as ServerStatusInfo;
        if (cached != null) return cached;

        ServerStatusInfo status;
        try
        {
            status = DetectServerStatus();
        }
        catch
        {
            status = new ServerStatusInfo();
        }

        // Kurz cachen, damit nicht jeder Seitenaufruf Prozesse und Ports abfragt.
        HttpRuntime.Cache.Insert(
            ServerStatusCacheKey,
            status,
            null,
            DateTime.UtcNow.AddSeconds(ServerStatusCacheSeconds),
            System.Web.Caching.Cache.NoSlidingExpiration);

        return status;
    }

    private static ServerStatusInfo DetectServerStatus()
    {
        var status = new ServerStatusInfo();

        if (FindServerProcessId() == 0) return status; // Prozess läuft nicht
        status.ProcessRunning = true;

        // Ein offener Spielport (UDP 17777) zeigt, dass der Server lauscht.
        // Bewusst nur der Spielport: 27015 kann auch von anderen Servern belegt sein.
        status.PortOpen = IsUdpPortOpen(ServerGamePort);

        // Steam-A2S über den öffentlichen Namen: liefert Name, Karte, Spieler
        // und bestätigt, dass der Server über denselben Weg erreichbar ist,
        // den auch Spieler benutzen.
        string serverName;
        string mapName;
        int players;
        int maxPlayers;
        if (TryQueryServer(ServerQueryTimeoutMs,
                out serverName, out mapName, out players, out maxPlayers))
        {
            status.QueryAnswered = true;
            status.ServerName = serverName;
            status.MapName = mapName;
            status.Players = players;
            status.MaxPlayers = maxPlayers;
        }

        status.Joinable = status.QueryAnswered || status.PortOpen;
        return status;
    }

    // GetProcesses() statt GetProcessesByName(): lange Prozessnamen (> 15 Zeichen)
    // werden von GetProcessesByName auf .NET Framework abgeschnitten.
    private static int FindServerProcessId()
    {
        Process[] processes;
        try
        {
            processes = Process.GetProcesses();
        }
        catch
        {
            return 0;
        }

        try
        {
            foreach (Process process in processes)
            {
                try
                {
                    if (string.Equals(process.ProcessName, ServerProcessName, StringComparison.OrdinalIgnoreCase))
                        return process.Id;
                }
                catch
                {
                    // Prozess kann zwischen Enumeration und Zugriff beendet worden sein.
                }
            }
        }
        finally
        {
            foreach (Process process in processes)
            {
                try { process.Dispose(); } catch { }
            }
        }

        return 0;
    }

    private static bool IsUdpPortOpen(int port)
    {
        try
        {
            foreach (IPEndPoint endpoint in IPGlobalProperties.GetIPGlobalProperties().GetActiveUdpListeners())
            {
                if (endpoint.Port == port) return true;
            }
        }
        catch
        {
        }
        return false;
    }

    // Steam-A2S-Statusabfrage (UDP) gegen ServerHost:ServerQueryPort.
    private static bool TryQueryServer(int timeoutMs,
        out string name, out string map, out int players, out int maxPlayers)
    {
        name = null;
        map = null;
        players = -1;
        maxPlayers = -1;

        IPAddress address = ResolveServerAddress(ServerHost);
        if (address == null) return false;

        try
        {
            byte[] request = BuildA2SInfoRequest(null);
            byte[] response;

            using (var udp = new UdpClient(address.AddressFamily))
            {
                udp.Client.SendTimeout = timeoutMs;
                udp.Client.ReceiveTimeout = timeoutMs;
                udp.Connect(new IPEndPoint(address, ServerQueryPort));

                udp.Send(request, request.Length);
                var remote = new IPEndPoint(IPAddress.Any, 0);
                response = udp.Receive(ref remote);

                // Neuere Server antworten zuerst mit einem Challenge-Code (0x41).
                if (response != null && response.Length >= 9 && response[4] == 0x41)
                {
                    byte[] challenge = { response[5], response[6], response[7], response[8] };
                    byte[] challenged = BuildA2SInfoRequest(challenge);
                    udp.Send(challenged, challenged.Length);
                    response = udp.Receive(ref remote);
                }
            }

            return TryParseA2SInfo(response, out name, out map, out players, out maxPlayers);
        }
        catch
        {
            // Timeout, kein Listener oder Port nicht erreichbar.
            return false;
        }
    }

    private static IPAddress ResolveServerAddress(string host)
    {
        IPAddress parsed;
        if (IPAddress.TryParse(host, out parsed)) return parsed;

        try
        {
            IPAddress fallback = null;
            foreach (IPAddress address in Dns.GetHostAddresses(host))
            {
                if (address.AddressFamily == AddressFamily.InterNetwork)
                    return address; // IPv4 bevorzugen (Icarus lauscht auf UDP/IPv4)
                if (fallback == null && address.AddressFamily == AddressFamily.InterNetworkV6)
                    fallback = address;
            }
            return fallback;
        }
        catch
        {
            return null;
        }
    }

    private static byte[] BuildA2SInfoRequest(byte[] challenge)
    {
        var bytes = new List<byte> { 0xFF, 0xFF, 0xFF, 0xFF, 0x54 };
        bytes.AddRange(System.Text.Encoding.ASCII.GetBytes("Source Engine Query\0"));
        if (challenge != null) bytes.AddRange(challenge);
        return bytes.ToArray();
    }

    private static bool TryParseA2SInfo(byte[] response, out string name, out string map, out int players, out int maxPlayers)
    {
        name = null;
        map = null;
        players = -1;
        maxPlayers = -1;

        // Header = 4 Byte 0xFF, Antworttyp 0x49 ('I'), danach die Protokollversion.
        if (response == null || response.Length < 6 || response[4] != 0x49) return false;

        int pos = 6;
        name = ReadA2SString(response, ref pos);
        map = ReadA2SString(response, ref pos);
        ReadA2SString(response, ref pos); // Ordner
        ReadA2SString(response, ref pos); // Spiel
        pos += 2; // App-ID

        if (name == null || pos + 2 > response.Length) return false;
        players = response[pos];
        maxPlayers = response[pos + 1];
        return true;
    }

    private static string ReadA2SString(byte[] buffer, ref int pos)
    {
        if (pos < 0 || pos >= buffer.Length) return null;
        int end = Array.IndexOf(buffer, (byte)0, pos);
        if (end < 0)
        {
            pos = buffer.Length;
            return null;
        }

        string text = System.Text.Encoding.UTF8.GetString(buffer, pos, end - pos);
        pos = end + 1;
        return text;
    }
</script>

<!DOCTYPE html>
<html lang="<%= HttpUtility.HtmlAttributeEncode(_lang) %>">
<head>
    <meta charset="UTF-8">
    <title><%= Server.HtmlEncode(T("Icarus Mod Downloads")) %></title>
    <style>
        html { 
            display: grid; 
            place-items: center; 
            min-height: 100vh; 
        }
        
        body { 
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; 
            padding: 40px; 
            background: #f9f9f9; 
            color: #333; 
            width: min(1120px, calc(100% - 80px)); 
        }

        /* Zwei Spalten: links News / Server-Status / IMC-Info, rechts die Download-Liste */
        .page-layout {
            display: grid;
            grid-template-columns: minmax(0, 1fr) minmax(0, .9fr);
            gap: 28px;
            align-items: start;
        }

        .col-left,
        .col-right { min-width: 0; }

        .col-right .section-title { margin-top: 0; }

        @media (max-width: 1060px) {
            body { width: min(700px, calc(100% - 80px)); }
            .page-layout { grid-template-columns: 1fr; gap: 0; }
            .col-right .section-title { margin-top: 50px; }
        }
        
        .section-title {
            display: flex;
            align-items: center;
            gap: 14px;
            margin: 50px 0 14px;
            padding: 0;
            border: none;
            font-size: 0.95em;
            font-weight: 600;
            letter-spacing: 0.14em;
            text-transform: uppercase;
            color: #443d2a;
        }

        /* gold accent bar: darker gold so it stays readable on the light page */
        .section-title::before {
            content: "";
            width: 4px;
            height: 1.1em;
            border-radius: 2px;
            background: #a87716;
        }

        /* thin line that fades out to the right, like the "GESTERN" divider on Steam */
        .section-title::after {
            content: "";
            flex: 1;
            height: 2px;
            border-radius: 1px;
            background: linear-gradient(to right, #a89a6e, transparent);
        }
        
        /* --- Hintergrund: Steam library_hero (1x / 2x), abgedunkelt + weichgezeichnet --- */
        :root {
            --hero-1x: url("https://cdn.akamai.steamstatic.com/steam/apps/1149460/library_hero.jpg");
            --hero-2x: url("https://cdn.akamai.steamstatic.com/steam/apps/1149460/library_hero_2x.jpg");
        }

        .page-bg {
            position: absolute;
            top: 0;
            left: 0;
            right: 0;
            height: max(320px, 34vw);
            overflow: hidden;
            z-index: -1;
            pointer-events: none;

            /* Unten sanft in die Seitenfarbe auslaufen lassen */
            -webkit-mask-image: linear-gradient(to bottom, #000 0%, #000 40%, transparent 100%);
            mask-image: linear-gradient(to bottom, #000 0%, #000 40%, transparent 100%);
        }

        .page-bg::before {
            content: "";
            position: absolute;
            inset: -24px; /* Überstand, damit der Blur an den Rändern nicht ausfranst */
            background-image: var(--hero-1x);
            background-size: cover;
            background-position: center top;
            background-repeat: no-repeat;
            filter: blur(3px) saturate(0.85);
            opacity: 0.5; /* Abdunkeln/Abschwächen */
        }

        /* Große oder hochauflösende Bildschirme: 2x-Variante (mit 1x als Fallback-Ebene).
           Handys bleiben bei 1x, um Daten zu sparen. */
        @media (min-width: 900px) and (min-resolution: 1.5dppx),
               (min-width: 900px) and (-webkit-min-device-pixel-ratio: 1.5),
               (min-width: 1921px) {
            .page-bg::before {
                background-image: var(--hero-2x), var(--hero-1x);
            }
        }

        /* --- Steam News Card(s) --- */
        .news-stack-wrap {
            position: relative;
            margin-bottom: 28px;
        }

        /* Unsichtbare Trefferflaeche in der vollen Stapelhoehe, damit ein Hover-Wechsel
           auf eine kuerzere Karte (Container schrumpft) kein mouseleave-Flackern ausloest. */
        .news-hover-bridge {
            position: absolute;
            z-index: 0;
        }

        .news-stack {
            display: grid;
            grid-template-columns: minmax(0, 1fr);
            align-items: start;
            justify-items: stretch;
        }

        .news-stack.has-stack {
            position: relative;
        }

        .news-stack.has-stack .news-card {
            grid-area: 1 / 1;
            width: 100%;
            box-sizing: border-box;
            transform-origin: top center;
            will-change: transform;
        }

        .news-stack.has-stack:not(.is-ready) .news-card {
            transition: none;
        }

        .news-stack.has-stack .news-card:not(.is-active) {
            cursor: pointer;
        }

        /* Vor dem JS-Lauf nur die oberste Karte zeigen (Fallback ohne JS) */
        .news-stack.has-stack:not(.is-ready) .news-card:not(.is-active) {
            visibility: hidden;
        }

        .news-card {
            position: relative;
            display: flex;
            flex-direction: column;
            padding: 12px;
            border-radius: 4px;
            background: linear-gradient(to right, #57513d 0%, #2b2a27 75%, #232321 100%);
            color: #fff;
            text-decoration: none;
            box-shadow: 0 2px 6px rgba(0,0,0,0.15);
            transition: transform 0.15s ease, box-shadow 0.15s ease, filter 0.15s ease;
        }

        .news-main {
            position: relative;
            display: flex;
            gap: 16px;
            align-items: flex-start;
            min-width: 0;
        }

        .news-stack .news-card {
            transition: transform 0.22s ease, opacity 0.18s ease, box-shadow 0.2s ease, filter 0.2s ease;
        }

        .news-card:hover {
            box-shadow: 0 6px 14px rgba(0,0,0,0.25);
            filter: brightness(1.08);
        }

        /* Nicht gestapelte Einzelkarte hebt sich beim Hover leicht an */
        .news-stack:not(.has-stack) .news-card:hover {
            transform: translateY(-1px);
        }

        /* Schmale Leiste am unteren Kartenrand: sichtbar, wenn die Karte im Stapel darunter liegt.
           Zeigt Titel + Tag/Zeit, damit die verdeckten Karten ohne Navigation erkennbar sind.
           Der Platz der Leiste wird per Grid-Row (0fr <-> 1fr) animiert, damit die Karte beim
           Auf-/Zuklappen ihre Hoehe stetig aendert (kein Sprung, kein Ueberstand unter den
           Stapel) und der Inhalt dabei wie zuvor sanft hoch-/runtergleitet. */
        .news-peek-wrap {
            display: grid;
            grid-template-rows: 0fr;
            margin: 0 -12px 0;
            transition: grid-template-rows 0.22s ease, margin-bottom 0.22s ease;
        }

        .news-card:not(.is-active) .news-peek-wrap {
            grid-template-rows: 1fr;
            margin-bottom: -12px;
        }

        .news-peek-clip {
            min-height: 0;
            overflow: hidden;
            border-radius: 0 0 4px 4px;
        }

        .news-peek {
            display: flex;
            align-items: center;
            gap: 8px;
            margin-top: 10px;
            padding: 6px 12px;
            border-top: 1px solid rgba(230, 195, 106, 0.3);
            background: rgba(0, 0, 0, 0.24);
            color: #d3cdbc;
            font-size: 0.74em;
            line-height: 1.4;
            white-space: nowrap;
        }

        .news-peek-dot {
            flex: none;
            width: 6px;
            height: 6px;
            border-radius: 50%;
            background: #e6c36a;
        }

        .news-peek-title {
            flex: 1;
            min-width: 0;
            overflow: hidden;
            text-overflow: ellipsis;
            font-weight: 600;
            color: #fff;
        }

        .news-peek-meta {
            flex: none;
            color: #b9b3a2;
        }

        .news-image {
            flex: 0 0 42%;
            width: 42%;
            aspect-ratio: 16 / 9;
            object-fit: cover;
            display: block;
            border-radius: 2px;
            background: rgba(0, 0, 0, 0.25);
        }

        .news-content {
            flex: 1;
            min-width: 0;
        }

        .news-title {
            font-size: 1.35em;
            font-weight: 600;
            line-height: 1.25;
            padding-right: 34px; /* Platz für das Extern-Badge */
        }

        .news-meta {
            margin-top: 8px;
            font-size: 0.7em;
            letter-spacing: 0.04em;
            text-transform: uppercase;
        }

        .news-tag { color: #e6c36a; font-weight: 600; }
        .news-time { color: #9aa0a8; margin-left: 4px; cursor: default; }

        .news-subtitle {
            margin-top: 10px;
            font-size: 0.95em;
            color: #dfe3e8;
        }

        .external-badge {
            position: absolute;
            /* relativ zu .news-main; negative Werte ruecken es in die obere rechte
               Ecke der Karte (12px Karten-Padding - 8px = 4px Abstand zum Rand) */
            top: -8px;
            right: -8px;
            width: 24px;
            height: 24px;
            display: grid;
            place-items: center;
            border-radius: 50%;
            background: rgba(0, 0, 0, 0.45);
            color: #e6c36a;
            font-size: 14px;
            line-height: 1;
        }

        @media (max-width: 560px) {
            .news-main { flex-direction: column; }
            .news-image { flex: none; width: 100%; }
        }

        @media (prefers-reduced-motion: reduce) {
            .news-stack.has-stack,
            .news-stack.has-stack .news-card,
            .news-card,
            .news-peek-wrap,
            .readme-modal,
            .readme-modal-dialog {
                transition: none;
            }
        }

        .mod-list { 
            list-style: none; 
            padding: 0; 
            margin: 0;
            display: flow-root; 
        }
        
        /* Zeile + kleiner Zusatzbutton rechts daneben */
        .mod-item {
            display: flex;
            align-items: stretch;
            gap: 8px;
            margin: 10px 0;
        }

        /* Die gesamte Zeile ist nun ein Block-Link – Stil der News-/IMC-Boxen */
        .mod-row { 
            background: linear-gradient(to right, #57513d 0%, #2b2a27 60%, #232321 100%);
            margin: 0; 
            padding: 14px 15px 14px 19px; 
            border-radius: 6px; 
            box-shadow: 0 2px 6px rgba(0,0,0,0.15); 
            display: flex; 
            flex: 1;
            min-width: 0;
            justify-content: space-between; 
            align-items: center; 
            position: relative;
            text-decoration: none;
            color: #fff;
            transition: transform 0.15s ease, box-shadow 0.15s ease, filter 0.15s ease;
            
            /* Basis-Ebene für alle Zeilen im Normalzustand */
            z-index: 1; 
        }

        /* Der eigentliche Download-Link in der Zeile (Name + Groesse) */
        .mod-row-link {
            display: flex;
            flex: 1;
            min-width: 0;
            justify-content: space-between;
            align-items: center;
            text-decoration: none;
            color: #fff;
        }

        .mod-row-link:focus-visible {
            outline: 2px solid #4a90d9;
            outline-offset: 3px;
            border-radius: 4px;
        }

        /* Kleiner (i)-Button: leuchtendes, diagonal abgeschnittenes Eck oben rechts in der
           Zeile. Absolut positioniert, damit er keinen Platz im Zeilenlayout kostet. */
        .readme-info-button {
            position: absolute;
            top: 0;
            right: 0;
            z-index: 2;
            width: 30px;
            height: 30px;
            padding: 4px 6px 0 0;
            display: flex;
            align-items: flex-start;
            justify-content: flex-end;
            box-sizing: border-box;
            overflow: hidden;
            border: none;
            border-radius: 0 6px 0 0;
            background: transparent;
            color: #232321;
            font-family: inherit;
            font-size: 13px;
            font-style: normal;
            font-weight: 800;
            /* Etwas kraeftiger, ohne die Position zu veraendern */
            -webkit-text-stroke: 0.3px currentColor;
            line-height: 1;
            cursor: pointer;
            /* Nur das Dreieck in ::before ist klickbar, nicht die transparente Ecke
               darunter (sonst wuerde z. B. ein Klick auf "MB" das Overlay oeffnen). */
            pointer-events: none;
            filter: drop-shadow(0 0 3px rgba(230, 195, 106, 0.35));
            transition: filter 0.18s ease, color 0.18s ease;
        }

        .readme-info-button::before {
            content: "";
            position: absolute;
            inset: 0;
            z-index: -1;
            pointer-events: auto;
            background: linear-gradient(225deg, rgba(248, 230, 174, 0.95) 0%, rgba(230, 195, 106, 0.72) 34%, rgba(230, 195, 106, 0.22) 72%, rgba(230, 195, 106, 0) 100%);
            clip-path: polygon(0 0, 100% 0, 100% 100%);
            transition: background 0.18s ease;
        }

        /* Leuchtende Kante entlang des diagonalen Schnitts */
        .readme-info-button::after {
            content: "";
            position: absolute;
            left: 50%;
            top: 50%;
            width: 45px;
            height: 2px;
            transform: translate(-50%, -50%) rotate(45deg);
            background: linear-gradient(90deg, rgba(230, 195, 106, 0) 0%, rgba(248, 230, 174, 0.95) 32%, #f8e6ae 62%, rgba(230, 195, 106, 0) 100%);
            box-shadow: 0 0 5px rgba(246, 224, 160, 0.9), 0 0 12px rgba(230, 195, 106, 0.5);
            opacity: 0.85;
            pointer-events: none;
            transition: opacity 0.18s ease;
        }

        .readme-info-button:hover,
        .readme-info-button:focus-visible {
            color: #1a1916;
            filter: drop-shadow(0 0 6px rgba(246, 224, 160, 0.8));
        }

        .readme-info-button:hover::before {
            background: linear-gradient(225deg, #f9e8b4 0%, rgba(236, 205, 122, 0.85) 38%, rgba(230, 195, 106, 0.3) 75%, rgba(230, 195, 106, 0) 100%);
        }

        .readme-info-button:hover::after {
            opacity: 1;
        }

        .readme-info-button:focus-visible {
            outline: 2px solid #4a90d9;
            outline-offset: -2px;
        }

        .mod-row::before {
            content: "";
            position: absolute;
            left: 0;
            top: 10px;
            bottom: 10px;
            width: 4px;
            border-radius: 0 2px 2px 0;
            background: rgba(230, 195, 106, 0.7);
            transition: background 0.15s ease;
        }
        
        /* Visuelles Feedback beim Hover über die Zeile */
        .mod-row:hover {
            filter: brightness(1.12);
            transform: translateY(-1px);
            box-shadow: 0 6px 14px rgba(0,0,0,0.25);
            
            /* Schiebt die aktive Zeile über alle nachfolgenden Zeilen/Buttons */
            z-index: 10; 
        }

        .mod-row:hover::before { background: #e6c36a; }
        
        .mod-name { 
            color: #fff; 
            font-weight: bold; 
            transition: color 0.15s ease;
        }
        
        .mod-row:hover .mod-name {
            color: #e6c36a;
            text-decoration: underline;
        }
        
        .size { 
            color: #cdc7b5; 
            font-size: 0.9em; 
            white-space: nowrap;
            margin-left: 10px;
            /* Etwas Abstand zur oberen rechten Ecke (Readme-Eckbutton) */
            margin-right: 10px;
        }

        /* kleiner imc://-Button rechts außerhalb der Download-Zeile */
        .imc-button {
            flex: none;
            align-self: center;
            width: 42px;
            height: 42px;
            box-sizing: border-box;
            display: block;
            overflow: hidden;
            border-radius: 6px;
            background: white;
            box-shadow: 0 2px 4px rgba(0,0,0,0.05);
            border: 1px solid transparent;
            transition: transform 0.15s ease, box-shadow 0.15s ease, border-color 0.15s ease;
        }

        .imc-button img {
            display: block;
            width: 100%;
            height: 100%;
            object-fit: cover;
            transition: transform 0.15s ease, filter 0.15s ease;
        }

        .imc-button:hover {
            border-color: #e6c36a;
            transform: translateY(-1px);
            box-shadow: 0 4px 8px rgba(0,0,0,0.08);
        }

        .imc-button:hover img {
            transform: scale(1.06);
            filter: brightness(1.08);
        }

        .imc-button:focus-visible {
            outline: 2px solid #4a90d9;
            outline-offset: 2px;
        }

        /* Referenz-Icon im Infotext: Optik wie der Download-Button, aber ohne Link-Funktion */
        .imc-button.is-reference {
            display: inline-block;
            width: 22px;
            height: 22px;
            margin: 0 3px;
            vertical-align: -5px;
            border-color: rgba(230, 195, 106, 0.45);
            box-shadow: none;
            cursor: default;
            pointer-events: none;
        }

        /* --- Readme Dropdown Styles --- */
        .readme-dropdown {
            position: absolute;
            top: 100%;
            left: 0;
            width: 100%;
            
            /* Begrenzt die Höhe dynamisch vor dem Bildschirmrand */
            max-height: calc(100vh - 100% - 40px); 
            overflow-y: auto;
            
            /* Dezent warm getoent + feine Goldkante, passend zu den Zeilen */
            background: rgba(250, 247, 238, 0.96);
            -webkit-backdrop-filter: blur(6px);
            backdrop-filter: blur(6px);
            border: 1px solid rgba(230, 195, 106, 0.42);
            border-top-color: rgba(230, 195, 106, 0.26);
            border-radius: 0 0 8px 8px;
            box-shadow: 0 10px 28px rgba(0, 0, 0, 0.18);
            padding: 13px 15px;
            box-sizing: border-box;
            scrollbar-color: rgba(200, 170, 90, 0.5) transparent;
            
            /* Stellt sicher, dass das Dropdown innerhalb der gehoverten Zeile oben liegt */
            z-index: 100; 
            
            white-space: pre-wrap;
            font-family: monospace;
            /* Feste px statt em: bei verschachtelten em + monospace skaliert Chrome
               die Fontgroesse sonst zusaetzlich herunter. */
            font-size: 12.5px;
            line-height: 1.5;
            color: #4b4638;
            
            /* Initial unsichtbar & ignoriert Klicks komplett für den Download */
            opacity: 0;
            visibility: hidden;
            pointer-events: none; 
            /* Ausblenden sofort; Einblenden erst nach 200ms Hover-Verweildauer
               (verhindert Flackern beim schnellen Ueberfahren der Liste). */
            transition: opacity 0.2s ease 0s, visibility 0.2s ease 0s;
        }

        /* Aktiviert das Dropdown beim Hover über die Zeile */
        .mod-row:hover .readme-dropdown {
            opacity: 1;
            visibility: visible;
            transition-delay: 0.2s, 0.2s;
        }

        /* --- Markdown-Darstellung (.md-Readmes) --- */
        .readme-dropdown.markdown,
        .readme-modal-body.markdown {
            white-space: normal;
            font-family: inherit;
            font-size: 0.9em;
        }

        .readme-dropdown.markdown > :first-child,
        .readme-modal-body.markdown > :first-child { margin-top: 0; }
        .readme-dropdown.markdown > :last-child,
        .readme-modal-body.markdown > :last-child  { margin-bottom: 0; }

        .readme-dropdown.markdown h1,
        .readme-dropdown.markdown h2,
        .readme-dropdown.markdown h3,
        .readme-modal-body.markdown h1,
        .readme-modal-body.markdown h2,
        .readme-modal-body.markdown h3 {
            border-bottom: none;
            padding-bottom: 0;
            margin: 0.8em 0 0.4em;
        }

        .readme-dropdown.markdown code,
        .readme-modal-body.markdown code {
            background: #eef;
            padding: 1px 4px;
            border-radius: 3px;
            font-size: 0.95em;
        }

        .readme-dropdown.markdown pre,
        .readme-modal-body.markdown pre {
            background: #eef;
            padding: 8px;
            border-radius: 4px;
            white-space: pre-wrap;
        }

        .readme-dropdown.markdown pre code,
        .readme-modal-body.markdown pre code { background: none; padding: 0; }

        .readme-dropdown.markdown table,
        .readme-modal-body.markdown table { border-collapse: collapse; }
        .readme-dropdown.markdown th,
        .readme-dropdown.markdown td,
        .readme-modal-body.markdown th,
        .readme-modal-body.markdown td { border: 1px solid #ccd; padding: 4px 8px; }

        /* Sanfte warme Farbakzente nur fuer das Hover-Dropdown */
        .readme-dropdown.markdown {
            font-size: 12.5px;
            line-height: 1.5;
        }
        .readme-dropdown.markdown h1,
        .readme-dropdown.markdown h2,
        .readme-dropdown.markdown h3 { color: #3d382a; }
        /* Kompaktere Ueberschriften im Hover-Dropdown (das Overlay bleibt groesser) */
        .readme-dropdown.markdown h1 { font-size: 1.28em; }
        .readme-dropdown.markdown h2 { font-size: 1.12em; }
        .readme-dropdown.markdown h3 { font-size: 1em; }
        .readme-dropdown.markdown a { color: #8a6a1f; }
        .readme-dropdown.markdown code,
        .readme-dropdown.markdown pre {
            background: rgba(230, 195, 106, 0.16);
            color: #5a4a1e;
            font-size: 1em;
        }
        .readme-dropdown.markdown blockquote {
            margin: 0.8em 0;
            padding: 2px 0 2px 12px;
            border-left: 3px solid rgba(230, 195, 106, 0.6);
            color: #6b6452;
        }
        .readme-dropdown.markdown th,
        .readme-dropdown.markdown td { border-color: rgba(140, 115, 50, 0.55); }
        .readme-dropdown.markdown th { background: rgba(230, 195, 106, 0.14); }
        .readme-dropdown.markdown hr {
            border: none;
            border-top: 1px solid rgba(110, 88, 32, 0.6);
            margin: 0.9em 0;
        }

        /* --- Readme-Overlay (oeffnet sich ueber den (i)-Button) --- */
        .readme-modal {
            position: fixed;
            inset: 0;
            z-index: 1000;
            display: flex;
            align-items: center;
            justify-content: center;
            padding: 24px;
            box-sizing: border-box;
            background: rgba(14, 13, 11, 0.55);
            -webkit-backdrop-filter: blur(4px);
            backdrop-filter: blur(4px);
            opacity: 0;
            visibility: hidden;
            transition: opacity 0.2s ease, visibility 0.2s ease;
        }

        .readme-modal.is-open {
            opacity: 1;
            visibility: visible;
        }

        .readme-modal-dialog {
            position: relative;
            display: flex;
            flex-direction: column;
            width: min(780px, 100%);
            max-height: min(84vh, 840px);
            border-radius: 8px;
            border: 1px solid rgba(230, 195, 106, 0.35);
            /* Leicht durchscheinendes dunkles Glas im Stil der Download-Zeilen */
            background: linear-gradient(160deg, rgba(72, 67, 50, 0.93) 0%, rgba(43, 42, 39, 0.94) 55%, rgba(30, 29, 27, 0.96) 100%);
            -webkit-backdrop-filter: blur(14px);
            backdrop-filter: blur(14px);
            box-shadow: 0 24px 60px rgba(0, 0, 0, 0.5), inset 0 1px 0 rgba(255, 255, 255, 0.06);
            overflow: hidden;
            transform: translateY(10px) scale(0.985);
            transition: transform 0.2s ease;
        }

        .readme-modal.is-open .readme-modal-dialog {
            transform: none;
        }

        /* Goldene Akzentleiste links, wie bei den Download-Zeilen */
        .readme-modal-dialog::before {
            content: "";
            position: absolute;
            left: 0;
            top: 14px;
            bottom: 14px;
            width: 4px;
            border-radius: 0 2px 2px 0;
            background: #e6c36a;
            pointer-events: none;
        }

        .readme-modal-header {
            display: flex;
            align-items: center;
            justify-content: space-between;
            gap: 16px;
            padding: 14px 16px 13px 24px;
            border-bottom: 1px solid rgba(230, 195, 106, 0.22);
            background: rgba(0, 0, 0, 0.16);
        }

        .readme-modal-heading {
            min-width: 0;
        }

        .readme-modal-kicker {
            margin-bottom: 3px;
            color: #e6c36a;
            font-size: 0.68em;
            font-weight: bold;
            letter-spacing: 0.14em;
            text-transform: uppercase;
        }

        .readme-modal-title {
            margin: 0;
            font-size: 1.02em;
            font-weight: bold;
            color: #f2ead4;
            overflow-wrap: anywhere;
        }

        .readme-modal-close {
            flex: none;
            width: 32px;
            height: 32px;
            padding: 0;
            display: inline-flex;
            align-items: center;
            justify-content: center;
            border: 1px solid rgba(230, 195, 106, 0.4);
            border-radius: 6px;
            background: rgba(0, 0, 0, 0.22);
            color: #e6c36a;
            font-size: 21px;
            line-height: 1;
            cursor: pointer;
            transition: background 0.15s ease, color 0.15s ease, border-color 0.15s ease;
        }

        .readme-modal-close:hover {
            background: #e6c36a;
            border-color: #e6c36a;
            color: #232321;
        }

        .readme-modal-close:focus-visible {
            outline: 2px solid #4a90d9;
            outline-offset: 2px;
        }

        .readme-modal-body {
            padding: 18px 24px 22px;
            overflow-y: auto;
            white-space: pre-wrap;
            font-family: Consolas, "Courier New", monospace;
            font-size: 0.88em;
            line-height: 1.6;
            color: #e9e4d6;
            /* Text im Overlay ist markierbar/kopierbar */
            -webkit-user-select: text;
            user-select: text;
            scrollbar-color: rgba(230, 195, 106, 0.45) transparent;
        }

        .readme-modal-body::selection,
        .readme-modal-body *::selection {
            background: rgba(230, 195, 106, 0.4);
            color: #fff;
        }

        /* Markdown im dunklen Overlay */
        .readme-modal-body.markdown a {
            color: #e6c36a;
        }

        .readme-modal-body.markdown h1,
        .readme-modal-body.markdown h2,
        .readme-modal-body.markdown h3 {
            color: #f2ead4;
        }

        .readme-modal-body.markdown h1 { font-size: 1.4em; }
        .readme-modal-body.markdown h2 { font-size: 1.2em; }
        .readme-modal-body.markdown h3 { font-size: 1.05em; }

        .readme-modal-body.markdown code {
            background: rgba(0, 0, 0, 0.34);
            color: #f3d98a;
        }

        .readme-modal-body.markdown pre {
            background: rgba(0, 0, 0, 0.34);
            border: 1px solid rgba(230, 195, 106, 0.16);
            padding: 10px 12px;
            border-radius: 6px;
            white-space: pre-wrap;
        }

        .readme-modal-body.markdown pre code {
            background: none;
            color: inherit;
        }

        .readme-modal-body.markdown blockquote {
            margin: 0.8em 0;
            padding: 2px 0 2px 12px;
            border-left: 3px solid rgba(230, 195, 106, 0.5);
            color: #cfc8b6;
        }

        .readme-modal-body.markdown th,
        .readme-modal-body.markdown td {
            border-color: rgba(230, 195, 106, 0.25);
        }

        .readme-modal-body.markdown th {
            background: rgba(0, 0, 0, 0.25);
        }

        .readme-modal-body.markdown hr {
            border: none;
            border-top: 1px solid rgba(230, 195, 106, 0.42);
        }

        body.readme-modal-open {
            overflow: hidden;
        }
        
        .empty-message {
            position: relative;
            background: linear-gradient(to right, #57513d 0%, #2b2a27 60%, #232321 100%);
            padding: 15px 15px 15px 19px;
            border-radius: 6px;
            color: #d3cdbc;
            font-style: italic;
        }

        .empty-message::before {
            content: "";
            position: absolute;
            left: 0;
            top: 10px;
            bottom: 10px;
            width: 4px;
            border-radius: 0 2px 2px 0;
            background: rgba(230, 195, 106, 0.7);
        }

        /* --- Server-Status-Box --- */
        .server-status {
            display: flex;
            align-items: center;
            gap: 16px;
            margin: 0 0 28px;
            padding: 16px 18px;
            border-radius: 8px;
            /* Feine Goldkante wie beim Readme-Popup; rechte Kante etwas kraeftiger,
               damit sie sich vom hellen Hintergrund abhebt. */
            border: 1px solid rgba(230, 195, 106, 0.42);
            border-top-color: rgba(230, 195, 106, 0.28);
            border-right-color: rgba(186, 150, 62, 0.72);
            border-left: 4px solid #c9c2a8;
            background: #fff;
            box-shadow: 0 4px 12px rgba(0, 0, 0, 0.06);
        }

        .server-status.is-online {
            border-left-color: #2f9e5f;
            background: linear-gradient(105deg, #fff 0%, #fff 58%, rgba(63,174,106,0.12) 100%);
        }

        .server-status.is-starting {
            border-left-color: #d9a53a;
            background: linear-gradient(105deg, #fff 0%, #fff 58%, rgba(230,195,106,0.18) 100%);
        }

        .server-status.is-offline {
            border-left-color: #c0bcb0;
            background: linear-gradient(105deg, #fff 0%, #fff 58%, rgba(154,160,168,0.10) 100%);
        }

        .status-dot {
            width: 12px;
            height: 12px;
            flex: none;
            border-radius: 50%;
            background: #b3afa3;
        }

        .server-status.is-online .status-dot {
            background: #2f9e5f;
            animation: status-pulse-online 2.6s ease-out infinite;
        }

        .server-status.is-starting .status-dot {
            background: #d9a53a;
            animation: status-pulse-starting 1.6s ease-out infinite;
        }

        @keyframes status-pulse-online {
            0%        { box-shadow: 0 0 0 0 rgba(47,158,95,0.40); }
            70%, 100% { box-shadow: 0 0 0 8px rgba(47,158,95,0); }
        }

        @keyframes status-pulse-starting {
            0%        { box-shadow: 0 0 0 0 rgba(217,165,58,0.45); }
            70%, 100% { box-shadow: 0 0 0 8px rgba(217,165,58,0); }
        }

        .status-main { min-width: 0; }

        .status-kicker {
            font-size: 0.68em;
            font-weight: 600;
            letter-spacing: 0.14em;
            text-transform: uppercase;
            color: #8a8473;
        }

        .status-title {
            margin-top: 2px;
            font-size: 1.02em;
            font-weight: 600;
            color: #333;
        }

        .status-detail {
            margin-top: 3px;
            font-size: 0.85em;
            color: #666;
            overflow-wrap: anywhere;
        }

        .status-chip {
            margin-left: auto;
            flex: none;
            padding: 4px 10px;
            border-radius: 999px;
            font-size: 0.66em;
            font-weight: 700;
            letter-spacing: 0.12em;
            text-transform: uppercase;
            color: #6f6a5c;
            background: rgba(0,0,0,0.05);
        }

        .server-status.is-online .status-chip {
            color: #1f7a49;
            background: rgba(63,174,106,0.14);
        }

        .server-status.is-starting .status-chip {
            color: #8a6414;
            background: rgba(230,195,106,0.25);
        }

        @media (prefers-reduced-motion: reduce) {
            .server-status.is-online .status-dot,
            .server-status.is-starting .status-dot { animation: none; }
        }

        @media (max-width: 560px) {
            .server-status { flex-wrap: wrap; gap: 12px; }
            .status-chip { margin-left: 28px; }
        }

        /* --- IMC Info-Box --- */
        .imc-info {
            display: flex;
            align-items: flex-start;
            gap: 16px;
            margin: 0;
            padding: 16px 18px;
            border-radius: 6px;
            background: linear-gradient(to right, #57513d 0%, #2b2a27 60%, #232321 100%);
            color: #d3cdbc;
            box-shadow: 0 2px 6px rgba(0,0,0,0.15);
        }

        .imc-info-icon {
            flex: none;
            display: block;
            width: 64px;
            height: 64px;
            border-radius: 8px;
            box-shadow: 0 0 0 1px rgba(230, 195, 106, 0.45), 0 3px 8px rgba(0,0,0,0.35);
        }

        .imc-info-main { min-width: 0; }

        .imc-info-kicker {
            font-size: 0.68em;
            font-weight: 600;
            letter-spacing: 0.14em;
            text-transform: uppercase;
            color: #e6c36a;
        }

        .imc-info-title {
            margin-top: 2px;
            font-size: 1.05em;
            font-weight: 600;
            color: #fff;
        }

        .imc-info-text {
            margin: 6px 0 0;
            font-size: 0.88em;
            line-height: 1.5;
            color: #d3cdbc;
        }

        .imc-info-text code {
            padding: 1px 5px;
            border-radius: 3px;
            background: rgba(0, 0, 0, 0.35);
            color: #f0e6c8;
            font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
            font-size: 0.95em;
            white-space: nowrap;
        }

        .imc-info-links {
            display: flex;
            flex-wrap: wrap;
            gap: 6px 16px;
            margin-top: 10px;
            font-size: 0.84em;
        }

        .imc-info-links a {
            color: #e6c36a;
            font-weight: 600;
            text-decoration: none;
        }

        .imc-info-links a:hover { text-decoration: underline; }

        .imc-info-links a:focus-visible {
            outline: 2px solid #4a90d9;
            outline-offset: 2px;
            border-radius: 2px;
        }

        @media (max-width: 560px) {
            .imc-info { gap: 12px; padding: 14px; }
            .imc-info-icon { width: 48px; height: 48px; }
        }

        @media (max-width: 350px) {
            .imc-info-text code { white-space: normal; }
        }
    </style>

</head>
<body>

    <div class="page-bg" aria-hidden="true"></div>

    <div class="page-layout">
    <div class="col-left">
    <%
        // News: neuestes Wochen-Update oben, neuere Hotfixes/News als Kartenstapel darunter
        var feed = GetLatestNews();
        if (feed.Ok && feed.Items.Count > 0)
        {
            var newsItems = feed.Items;
            bool hasStack = newsItems.Count > 1;
            int defaultIndex = feed.DefaultIndex;
    %>
    <div class="news-stack-wrap">
        <div class="news-stack<%= hasStack ? " has-stack" : "" %>"<% if (hasStack) { %> data-default-active="<%= defaultIndex %>"<% } %>>
        <% for (int ni = 0; ni < newsItems.Count; ni++) { var news = newsItems[ni]; %>
            <!-- news image source: <%= news.ImageSource %> -->
            <a class="news-card<%= ni == defaultIndex ? " is-active" : "" %>" data-index="<%= ni %>" href="<%= HttpUtility.HtmlAttributeEncode(news.Url) %>" target="_blank" rel="noopener noreferrer" title="<%= HttpUtility.HtmlAttributeEncode(T("Auf Steam öffnen")) %>">
                <div class="news-main">
                    <% if (!string.IsNullOrEmpty(news.ImageUrl)) { %>
                        <img class="news-image" src="<%= HttpUtility.HtmlAttributeEncode(news.ImageUrl) %>" alt="" loading="lazy">
                    <% } %>
                    <div class="news-content">
                        <div class="news-title"><%= Server.HtmlEncode(news.Title) %></div>
                        <div class="news-meta">
                            <span class="news-tag"><%= Server.HtmlEncode(TagForType(news.EventType)) %></span>
                            <time class="news-time" datetime="<%= news.PostedUtc.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", CultureInfo.InvariantCulture) %>" title="<%= HttpUtility.HtmlAttributeEncode(FullDate(news.PostedUtc)) %>"><%= Server.HtmlEncode(TimeLabel(news.PostedUtc)) %></time>
                        </div>
                        <% if (!string.IsNullOrEmpty(news.Subtitle)) { %>
                            <div class="news-subtitle"><%= Server.HtmlEncode(news.Subtitle) %></div>
                        <% } %>
                    </div>
                    <span class="external-badge" aria-hidden="true">↗</span>
                </div>
                <% if (hasStack) { %>
                    <div class="news-peek-wrap">
                        <div class="news-peek-clip">
                            <div class="news-peek">
                                <span class="news-peek-dot" aria-hidden="true"></span>
                                <span class="news-peek-title"><%= Server.HtmlEncode(news.Title) %></span>
                                <span class="news-peek-meta"><%= Server.HtmlEncode(TagForType(news.EventType)) %> · <%= Server.HtmlEncode(TimeLabel(news.PostedUtc)) %></span>
                            </div>
                        </div>
                    </div>
                <% } %>
            </a>
        <% } %>
        </div>
    </div>
    <%
        }
    %>

    <%
        // Live-Status des Icarus-Servers (Prozess läuft + Server beitretbar)
        var server = GetServerStatus();
        var serverView = BuildServerStatusView(server);
    %>
    <div class="server-status <%= serverView.CssClass %>" role="status" aria-live="polite">
        <span class="status-dot" aria-hidden="true"></span>
        <div class="status-main">
            <div class="status-kicker">Icarus Server</div>
            <div class="status-title"><%= Server.HtmlEncode(serverView.Title) %></div>
            <div class="status-detail"><%= Server.HtmlEncode(serverView.Detail) %></div>
        </div>
        <span class="status-chip"><%= Server.HtmlEncode(serverView.State) %></span>
    </div>

    <div class="imc-info">
        <img class="imc-info-icon" src="icon-64.png" alt="<%= HttpUtility.HtmlAttributeEncode(T("IMC-Logo")) %>" width="64" height="64" loading="lazy">
        <div class="imc-info-main">
            <div class="imc-info-kicker">IMC · Icarus Mod CLI</div>
            <div class="imc-info-title"><%= Server.HtmlEncode(T("Mods installieren & verwalten mit IMC")) %></div>
            <p class="imc-info-text">
                <%= Server.HtmlEncode(T("IMC ist ein Open-Source-Kommandozeilen-Tool (eine Datei für Windows und Linux), das Icarus-Mods herunterlädt, zu einem spielfertigen Modpack bündelt und nach jedem Content-Update neu baut – für den eigenen PC und für Server.")) %>
            </p>
            <p class="imc-info-text">
                <%= Server.HtmlEncode(T("Das Symbol")) %>
                <span class="imc-button is-reference" title="<%= HttpUtility.HtmlAttributeEncode(T("Beispiel: IMC-Download-Button")) %>" aria-hidden="true"><img src="icon-64.png" alt="" width="22" height="22" loading="lazy"></span>
                <%= Server.HtmlEncode(T("rechts neben jedem Download übergibt die Datei direkt an IMC; danach fragt IMC, ob das Modpack direkt in den Spiel-Ordner deployt werden soll.")) %>
            </p>
            <p class="imc-info-text">
                <%= T("install_block") %>
            </p>
            <div class="imc-info-links">
                <a href="https://github.com/BananaAcid/icarus-mod-cli" target="_blank" rel="noopener noreferrer"><%= Server.HtmlEncode(T("GitHub & Anleitung")) %> <span aria-hidden="true">↗</span></a>
                <a href="https://github.com/BananaAcid/icarus-mod-cli/releases" target="_blank" rel="noopener noreferrer"><%= Server.HtmlEncode(T("Releases herunterladen")) %> <span aria-hidden="true">↗</span></a>
            </div>
        </div>
    </div>
    </div><!-- /col-left -->

    <div class="col-right">
    <h2 class="section-title"><%= Server.HtmlEncode(T("Verfügbare Mod-Packs:")) %></h2>
    <div class="mod-list">
        <%
            // Nur Dateien aus dem Download-Unterordner anbieten.
            string downloadsPath = Server.MapPath(DownloadsFolder);
            string downloadsUrl = DownloadsFolder.TrimEnd('/') + "/";

            var files = new List<FileInfo>();
            string rootPath = null;

            if (Directory.Exists(downloadsPath))
            {
                // Basis-Pfad mit abschliessendem Trenner fuer die Containment-Pruefung.
                rootPath = Path.GetFullPath(downloadsPath).TrimEnd(Path.DirectorySeparatorChar)
                           + Path.DirectorySeparatorChar;

                files = Directory.GetFiles(downloadsPath, "*", SearchOption.TopDirectoryOnly)
                                 .Select(f => new FileInfo(f))
                                 // nur freigegebene Download-Endungen (case-insensitive)
                                 .Where(f => DownloadExtensions.Contains(f.Extension, StringComparer.OrdinalIgnoreCase))
                                 // keine Verzeichnisse, Verknuepfungen (Reparse Points), versteckten/system Dateien
                                 .Where(f => (f.Attributes & (FileAttributes.Directory | FileAttributes.ReparsePoint
                                                              | FileAttributes.Hidden | FileAttributes.System)) == 0)
                                 // Defense in Depth: der aufgeloeste Pfad muss im Download-Ordner liegen
                                 .Where(f => Path.GetFullPath(f.FullName).StartsWith(rootPath, StringComparison.OrdinalIgnoreCase))
                                 .OrderByDescending(f => f.LastWriteTimeUtc)
                                 .ToList();
            }

            foreach (var file in files)
            {
                // Dateigroesse lesbar formatieren (in MB)
                double sizeInMb = (double)file.Length / (1024 * 1024);

                // Passende Readme (.txt oder .md) neben der Datei suchen, erster Treffer gewinnt.
                string readmeContent = null;
                bool isMarkdown = false;

                foreach (var ext in ReadmeExtensions)
                {
                    string readmePath = file.FullName + ext;
                    var readmeInfo = new FileInfo(readmePath);
                    if (!readmeInfo.Exists) continue;
                    if ((readmeInfo.Attributes & FileAttributes.ReparsePoint) != 0) continue;
                    if (readmeInfo.Length > MaxReadmeBytes) continue;

                    readmeContent = File.ReadAllText(readmePath);
                    isMarkdown = ext == ".md";
                    break;
                }

                // Dateiname fuer die URL kodieren und fuer das Attribut HTML-kodieren,
                // damit Sonderzeichen keinen Markup-/URL-Bruch erzeugen.
                string downloadUrl = downloadsUrl + Uri.EscapeDataString(file.Name);
                // Absolute Download-URL fuer den imc://-Button (der Handler uebergibt
                // "https://…/downloads/datei.zip" direkt an `imc mods download`).
                string imcHref = "imc://" + new Uri(Request.Url, downloadUrl).AbsoluteUri;
                %>
                <div class="mod-item">
                    <div class="mod-row">
                        <a class="mod-row-link" href="<%= HttpUtility.HtmlAttributeEncode(downloadUrl) %>" aria-label="<%= HttpUtility.HtmlAttributeEncode(T("{0} herunterladen", file.Name)) %>" title="<%= HttpUtility.HtmlAttributeEncode(T("Herunterladen")) %>">
                            <span class="mod-name"><%= Server.HtmlEncode(file.Name) %></span>
                            <span class="size"><%= sizeInMb.ToString("0.00") %> MB</span>
                        </a>
                        <% if (readmeContent != null) { %>
                            <button type="button" class="readme-info-button" title="<%= HttpUtility.HtmlAttributeEncode(T("Readme anzeigen")) %>" aria-label="<%= HttpUtility.HtmlAttributeEncode(T("Readme zu {0} anzeigen", file.Name)) %>">i</button>
                        <% } %>

                        <% if (readmeContent != null) { %>
                            <div class="readme-dropdown<%= isMarkdown ? " markdown" : "" %>"><%= Server.HtmlEncode(readmeContent) %></div>
                        <% } %>
                    </div>
                    <a class="imc-button" href="<%= HttpUtility.HtmlAttributeEncode(imcHref) %>" title="<%= HttpUtility.HtmlAttributeEncode(T("Mit IMC herunterladen / installieren")) %>" aria-label="<%= HttpUtility.HtmlAttributeEncode(T("{0} mit IMC herunterladen / installieren", file.Name)) %>">
                        <img src="icon-64.png" alt="" width="42" height="42" loading="lazy">
                    </a>
                </div>
                <%
            }

            if (files.Count == 0)
            {
                Response.Write("<div class='empty-message'>" + Server.HtmlEncode(T("Keine Mods im Download-Verzeichnis gefunden.")) + "</div>");
            }
        %>
    </div>
    </div><!-- /col-right -->
    </div><!-- /page-layout -->

    <div class="readme-modal" id="readme-modal" role="dialog" aria-modal="true" aria-labelledby="readme-modal-title" aria-hidden="true">
        <div class="readme-modal-dialog">
            <div class="readme-modal-header">
                <div class="readme-modal-heading">
                    <div class="readme-modal-kicker"><%= Server.HtmlEncode(T("Readme")) %></div>
                    <h3 class="readme-modal-title" id="readme-modal-title"></h3>
                </div>
                <button type="button" class="readme-modal-close" title="<%= HttpUtility.HtmlAttributeEncode(T("Schließen")) %>" aria-label="<%= HttpUtility.HtmlAttributeEncode(T("Readme schließen")) %>">×</button>
            </div>
            <div class="readme-modal-body"></div>
        </div>
    </div>

    <script src="lib/showdown.min.js"></script>
    <script src="lib/purify.min.js"></script>
    <script>
        var PAGE_LOCALE = '<%= HttpUtility.JavaScriptStringEncode(_culture.Name) %>';
        const converter = new showdown.Converter({
            tables: true,
            strikethrough: true,
            tasklists: true,
            simplifiedAutoLink: true
        });

        document.querySelectorAll('.readme-dropdown.markdown').forEach(function (el) {
            // Der Server HTML-kodiert die Datei; textContent liefert das ursprüngliche Markdown zurück
            var html = converter.makeHtml(el.textContent);
            // Readme-Markdown kann rohes HTML enthalten -> nur sanitisiert einsetzen.
            // Ohne DOMPurify bleibt der HTML-kodierte Rohtext stehen, nie ungeprüftes HTML.
            if (window.DOMPurify) {
                el.innerHTML = DOMPurify.sanitize(html, { USE_PROFILES: { html: true } });
            }
        });

        // Readme-Overlay: (i)-Button in einer Download-Zeile oeffnet die Readme als
        // auswaehlbaren/kopierbaren Text in einem leicht durchscheinenden Overlay.
        (function () {
            var modal = document.getElementById('readme-modal');
            if (!modal) return;
            var titleEl = modal.querySelector('.readme-modal-title');
            var bodyEl = modal.querySelector('.readme-modal-body');
            var closeBtn = modal.querySelector('.readme-modal-close');
            var lastFocus = null;
            var shouldRestoreFocus = false;

            function openModal(source, name, restoreFocus) {
                shouldRestoreFocus = !!restoreFocus;
                titleEl.textContent = name || '';
                bodyEl.className = 'readme-modal-body' + (source.classList.contains('markdown') ? ' markdown' : '');
                // Inhalt kopieren (bereits sanierte Markdown-Ausgabe bzw. server-seitig
                // HTML-kodierter Text), damit das Hover-Dropdown unveraendert bleibt.
                bodyEl.innerHTML = source.innerHTML;
                bodyEl.scrollTop = 0;
                lastFocus = document.activeElement;
                modal.classList.add('is-open');
                modal.setAttribute('aria-hidden', 'false');
                document.body.classList.add('readme-modal-open');
                // Fokus erst setzen, wenn das Modal sichtbar ist (sonst greift focus() nicht).
                window.setTimeout(function () { closeBtn.focus(); }, 40);
            }

            function closeModal() {
                if (!modal.classList.contains('is-open')) return;
                modal.classList.remove('is-open');
                document.body.classList.remove('readme-modal-open');
                // Fokus zuerst zurueckgeben, danach aria-hidden setzen (sonst
                // warnt der Browser ueber aria-hidden auf einem fokussierten Element).
                // Nur bei Tastatur-Oeffnung zurueckfokussieren: nach Mausklick + Esc
                // wuerde der (i)-Button sonst einen blauen Fokusring bekommen.
                if (shouldRestoreFocus && lastFocus && lastFocus !== document.body && typeof lastFocus.focus === 'function') {
                    lastFocus.focus();
                } else if (document.activeElement && modal.contains(document.activeElement)) {
                    document.activeElement.blur();
                }
                lastFocus = null;
                shouldRestoreFocus = false;
                modal.setAttribute('aria-hidden', 'true');
            }

            document.querySelectorAll('.readme-info-button').forEach(function (btn) {
                btn.addEventListener('click', function (ev) {
                    ev.preventDefault();
                    ev.stopPropagation();
                    var item = btn.closest('.mod-item');
                    if (!item) return;
                    var source = item.querySelector('.readme-dropdown');
                    if (!source) return;
                    var nameEl = item.querySelector('.mod-name');
                    // ev.detail === 0 -> per Tastatur (Enter/Leertaste) ausgeloest
                    openModal(source, nameEl ? nameEl.textContent : '', ev.detail === 0);
                });
            });

            closeBtn.addEventListener('click', closeModal);
            modal.addEventListener('click', function (ev) {
                if (ev.target === modal) closeModal();
            });
            document.addEventListener('keydown', function (ev) {
                if (ev.key === 'Escape' && modal.classList.contains('is-open')) closeModal();
            });
        })();

        // Tooltip mit vollem Datum in der Zeitzone des Besuchers (wie im Steam-Hub)
        document.querySelectorAll('time.news-time').forEach(function (el) {
            var d = new Date(el.getAttribute('datetime'));
            if (isNaN(d.getTime())) return;
            el.title = d.toLocaleString(PAGE_LOCALE, {
                weekday: 'short',
                day: 'numeric',
                month: 'long',
                year: 'numeric',
                hour: '2-digit',
                minute: '2-digit',
                timeZoneName: 'short'
            });
        });

        // News-Kartenstapel: neuestes Wochen-Update oben, neuere Eintraege darunter.
        // Hover ueber den sichtbaren Rand einer darunterliegenden Karte (oder ueber
        // den passenden Pill) holt sie voruebergehend nach oben; Verlassen -> Default.
        (function () {
            var wrap = document.querySelector('.news-stack-wrap');
            if (!wrap) return;
            var stack = wrap.querySelector('.news-stack.has-stack');
            if (!stack) return;
            var cards = Array.prototype.slice.call(stack.querySelectorAll('.news-card'));
            if (cards.length < 2) return;
            var defaultActive = parseInt(stack.getAttribute('data-default-active'), 10);
            if (isNaN(defaultActive) || defaultActive < 0 || defaultActive >= cards.length) defaultActive = cards.length - 1;
            var active = defaultActive;
            var bridge = document.createElement('div');
            bridge.className = 'news-hover-bridge';
            bridge.setAttribute('aria-hidden', 'true');
            wrap.appendChild(bridge);

            function measurePeek() {
                for (var i = 0; i < cards.length; i++) {
                    if (i === active) continue;
                    var peek = cards[i].querySelector('.news-peek');
                    if (peek && peek.offsetHeight > 0) return peek.offsetHeight;
                }
                return 30;
            }

            function measureBases() {
                // Basis = Kartenhoehe ohne Peek-Leiste (Inhalt + Padding), unabhaengig vom
                // aktuellen Auf-/Zuklapp-Zustand der Leiste.
                var bases = [];
                for (var i = 0; i < cards.length; i++) {
                    var main = cards[i].querySelector('.news-main');
                    var cs = window.getComputedStyle(cards[i]);
                    bases.push(main.offsetHeight
                        + parseFloat(cs.paddingTop || '0')
                        + parseFloat(cs.paddingBottom || '0'));
                }
                return bases;
            }

            // Position der Karte im Standardstapel unterhalb des Wochen-Updates (1 = erste).
            function defaultDepth(index) {
                return index < defaultActive ? index + 1 : index;
            }

            function apply() {
                var i, card;
                for (i = 0; i < cards.length; i++) {
                    var on = i === active;
                    cards[i].classList.toggle('is-active', on);
                }

                var bases = measureBases();
                var peekH = measurePeek();
                var step = peekH + 2;
                // Zusaetzliche Kartenhoehe durch die ausgeklappte Peek-Leiste
                // (10px Abstand oben, 12px negativer Unterrand -> buendig mit der Karte).
                var peekExtra = Math.max(0, peekH - 2);
                var defaultBase = bases[defaultActive];
                var envelope = defaultBase + (cards.length - 1) * step;
                var maxBase = 0;
                for (i = 0; i < cards.length; i++) {
                    if (bases[i] > maxBase) maxBase = bases[i];
                }

                // Feste Stapelhoehe: der Platz der grossen Standardkarte bleibt reserviert,
                // damit ein Hover-Wechsel die Seite nicht verschiebt. Kein Zuschlag, damit
                // die sichtbare Unterkante exakt am Stapelende liegt (gleicher Abstand wie unten).
                var stackHeight = Math.max(envelope, maxBase);
                stack.style.height = stackHeight + 'px';
                bridge.style.top = stack.offsetTop + 'px';
                bridge.style.left = stack.offsetLeft + 'px';
                bridge.style.width = stack.offsetWidth + 'px';
                bridge.style.height = stackHeight + 'px';

                var defaultState = active === defaultActive;
                for (i = 0; i < cards.length; i++) {
                    card = cards[i];
                    if (i === active) {
                        card.style.zIndex = String(cards.length + 10);
                        card.style.opacity = '1';
                        card.style.pointerEvents = 'auto';
                        card.style.clipPath = '';
                        var tyActive = 0;
                        if (!defaultState) {
                            // Kuerzere Karte bleibt am unteren Rand ihres urspruenglichen
                            // Tab-Platzes (bzw. des reservierten Stapels) stehen.
                            var bottom = Math.max(defaultBase + defaultDepth(i) * step, bases[i]);
                            tyActive = bottom - bases[i];
                        }
                        card.style.transform = 'translateY(' + tyActive.toFixed(2) + 'px) scale(1)';
                        continue;
                    }
                    if (defaultState) {
                        var depth = defaultDepth(i);
                        var scale = Math.max(0.9, 1 - depth * 0.015);
                        // Unterkante der Karte exakt unter die aktive Karte + Stapelversatz legen.
                        // Endhoehe inkl. Peek-Leiste aus den stabilen Basiswerten rechnen (nicht
                        // card.offsetHeight: das ist mitten in der Auf-/Zuklapp-Animation ungenau).
                        var ty = defaultBase + depth * step - (bases[i] + peekExtra) * scale;
                        card.style.zIndex = String(cards.length - depth);
                        card.style.opacity = '1';
                        card.style.pointerEvents = 'auto';
                        card.style.transform = 'translateY(' + ty.toFixed(2) + 'px) scale(' + scale.toFixed(4) + ')';
                        // Karten, die hoeher als die aktive Karte sind, ragen sonst oben aus dem
                        // Stapel heraus und fangen dort den Mauszeiger ab.
                        var clipTop = ty < 0 ? (-ty / scale) : 0;
                        card.style.clipPath = clipTop > 0.5
                            ? 'inset(' + clipTop.toFixed(2) + 'px 0px 0px 0px round 0px 0px 4px 4px)'
                            : '';
                    } else {
                        // Im Hover-Zustand liegen die uebrigen Karten unsichtbar hinter
                        // der aktiven Karte (keine Hover-Schleife unter dem Mauszeiger).
                        card.style.zIndex = '1';
                        card.style.opacity = '0';
                        card.style.pointerEvents = 'none';
                        card.style.clipPath = '';
                    }
                }
                stack.classList.add('is-ready');
            }

            function setActive(index) {
                if (index === active) return;
                active = index;
                apply();
            }

            var pointerType = 'mouse';
            cards.forEach(function (card, i) {
                var pressedActive = false;
                card.addEventListener('mouseenter', function () { setActive(i); });
                card.addEventListener('focus', function () { setActive(i); });
                card.addEventListener('pointerdown', function (ev) {
                    pointerType = ev.pointerType || 'mouse';
                    pressedActive = (i === active);
                });
                card.addEventListener('click', function (ev) {
                    // Auf Touch/Pen holt der erste Tap die verdeckte Karte nach oben,
                    // erst der zweite Tap auf die aktive Karte oeffnet Steam.
                    if (pointerType !== 'mouse' && !pressedActive) {
                        ev.preventDefault();
                        setActive(i);
                    }
                });
            });

            // Stapel verlassen -> Standardkarte (Wochen-Update) wieder nach oben.
            wrap.addEventListener('mouseleave', function () { setActive(defaultActive); });
            wrap.addEventListener('focusout', function (ev) {
                if (!wrap.contains(ev.relatedTarget)) setActive(defaultActive);
            });

            window.addEventListener('resize', apply);
            stack.querySelectorAll('.news-image').forEach(function (img) {
                img.addEventListener('load', apply);
            });

            apply();
        })();

        // Server- und Spielerstatus alle 10 Sekunden aktualisieren.
        // Das JSON liefert dieselbe default.aspx über ?serverstatus=1.
        (function () {
            var box = document.querySelector('.server-status');
            if (!box) return;
            var chip = box.querySelector('.status-chip');
            var title = box.querySelector('.status-title');
            var detail = box.querySelector('.status-detail');
            var timer = null;

            function setText(el, text) {
                if (el.textContent !== text) el.textContent = text;
            }

            function refresh() {
                var url = window.location.pathname + '?serverstatus=1&lang=<%= HttpUtility.JavaScriptStringEncode(_lang) %>&_=' + Date.now();
                fetch(url, { headers: { 'Accept': 'application/json' }, cache: 'no-store' })
                    .then(function (res) { return res.ok ? res.json() : null; })
                    .then(function (s) {
                        if (!s) return;
                        var nextClass = 'server-status ' + s.className;
                        if (box.className !== nextClass) box.className = nextClass;
                        setText(chip, s.state);
                        setText(title, s.title);
                        setText(detail, s.detail);
                    })
                    .catch(function () { /* Netzwerkfehler: Anzeige unverändert lassen */ });
            }

            function start() {
                if (timer === null) timer = setInterval(refresh, 10000);
            }

            function stop() {
                if (timer !== null) {
                    clearInterval(timer);
                    timer = null;
                }
            }

            start();

            // Im Hintergrund nicht weiter pollen, beim Zurückkehren sofort aktualisieren.
            document.addEventListener('visibilitychange', function () {
                if (document.hidden) {
                    stop();
                } else {
                    refresh();
                    start();
                }
            });
        })();
    </script>

</body>
</html>
