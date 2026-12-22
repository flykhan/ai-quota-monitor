// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get navQuota => 'Quota';

  @override
  String get navAccounts => 'Accounts';

  @override
  String get navSettings => 'Settings';

  @override
  String get refresh => 'Refresh';

  @override
  String get refreshNow => 'Refresh now';

  @override
  String get openTokenBar => 'Open QuotaLens';

  @override
  String get quit => 'Quit';

  @override
  String get cancel => 'Cancel';

  @override
  String get delete => 'Delete';

  @override
  String get edit => 'Edit';

  @override
  String get save => 'Save';

  @override
  String get later => 'Later';

  @override
  String get addAccount => 'Add account';

  @override
  String get systemDefault => 'System';

  @override
  String get languageZh => '简体中文';

  @override
  String get languageEn => 'English';

  @override
  String get justNow => 'Just now';

  @override
  String minutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes ago',
      one: '1 minute ago',
    );
    return '$_temp0';
  }

  @override
  String hoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours ago',
      one: '1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String daysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days ago',
      one: '1 day ago',
    );
    return '$_temp0';
  }

  @override
  String get resetImminent => 'Resetting soon';

  @override
  String get lessThanMinute => 'Less than 1 min';

  @override
  String countdownDaysHours(int days, int hours) {
    return '${days}d ${hours}h';
  }

  @override
  String countdownDays(int days) {
    return '${days}d';
  }

  @override
  String countdownHoursMinutes(int hours, int minutes) {
    return '${hours}h ${minutes}m';
  }

  @override
  String countdownHours(int hours) {
    return '${hours}h';
  }

  @override
  String countdownMinutes(int minutes) {
    return '${minutes}m';
  }

  @override
  String resetsIn(String countdown) {
    return 'Resets in $countdown';
  }

  @override
  String resetTomorrow(String time) {
    return 'Tomorrow $time';
  }

  @override
  String resetWeekday(String weekday, String time) {
    return '$weekday $time';
  }

  @override
  String resetDate(String date, String time) {
    return '$date $time';
  }

  @override
  String monthDay(int month, int day) {
    return '$month/$day';
  }

  @override
  String get weekdayMon => 'Mon';

  @override
  String get weekdayTue => 'Tue';

  @override
  String get weekdayWed => 'Wed';

  @override
  String get weekdayThu => 'Thu';

  @override
  String get weekdayFri => 'Fri';

  @override
  String get weekdaySat => 'Sat';

  @override
  String get weekdaySun => 'Sun';

  @override
  String timeWithAgo(String time, String ago) {
    return '$time ($ago)';
  }

  @override
  String updatedAgo(String time) {
    return 'Updated $time';
  }

  @override
  String get listSeparator => ', ';

  @override
  String get sentenceJoin => '. ';

  @override
  String get labelWeekly => 'Weekly';

  @override
  String get labelMonthly => 'Monthly';

  @override
  String get labelDaily => 'Daily';

  @override
  String get labelFiveHour => '5-hour';

  @override
  String get labelThisMonth => 'This month';

  @override
  String get labelToday => 'Today';

  @override
  String get labelQuota => 'Quota';

  @override
  String labelHours(int count) {
    return '$count-hour';
  }

  @override
  String labelDays(int count) {
    return '$count-day';
  }

  @override
  String get cursorMonthlyQuota => 'Monthly quota';

  @override
  String get cursorApiModels => 'API models';

  @override
  String get windowOpusWeekly => 'Opus weekly';

  @override
  String get windowSonnetWeekly => 'Sonnet weekly';

  @override
  String get unlimited => 'Unlimited';

  @override
  String get creditsBalance => 'Credits balance';

  @override
  String get creditsSpendLimit => 'Monthly credits limit';

  @override
  String get extraUsage => 'Extra usage';

  @override
  String get cursorPlanUsage => 'This month\'s usage';

  @override
  String get cursorOnDemand => 'On-demand usage';

  @override
  String get cursorTeamOnDemand => 'Team on-demand usage';

  @override
  String get sourceCursorLocal => 'Cursor local login';

  @override
  String get sourceServer => 'Server';

  @override
  String get localLogin => 'Local login';

  @override
  String get remainingSuffix => 'left';

  @override
  String usedPercent(String value) {
    return 'Used $value';
  }

  @override
  String paceAhead(int percent) {
    return '$percent% ahead of pace';
  }

  @override
  String paceBehind(int percent) {
    return '$percent% behind pace';
  }

  @override
  String paceTooltip(int percent) {
    return 'Linear pace would leave $percent%';
  }

  @override
  String get noData => 'No data';

  @override
  String get providerAccountLink => 'Account';

  @override
  String get providerProjectLink => 'Project';

  @override
  String openProviderAccountOverview(String provider) {
    return 'Open $provider account overview';
  }

  @override
  String openProviderWebsite(String provider) {
    return 'Open $provider website';
  }

  @override
  String get openProviderWebsiteFailed => 'Could not open the webpage. Try again.';

  @override
  String staleDataNotice(String error) {
    return 'Showing last data: $error';
  }

  @override
  String fromDevice(String origin) {
    return 'From $origin';
  }

  @override
  String get syncNeedsServerConfig => 'Enter the server URL and token in Settings first';

  @override
  String syncFailed(String error) {
    return 'Sync failed: $error';
  }

  @override
  String unsupportedProvider(String providerId) {
    return 'Unsupported service: $providerId';
  }

  @override
  String get serverTokenInvalid => 'Connected, but the token is invalid';

  @override
  String get syncModeOff => 'Off';

  @override
  String get syncModeServerView => 'View server data';

  @override
  String get syncModePush => 'Push this device';

  @override
  String get quotaLoading => 'Loading quotas…';

  @override
  String get noAccountsYetPanel => 'No accounts yet\nOpen QuotaLens to add a service';

  @override
  String get noQuotaDataYet => 'No quota data yet';

  @override
  String get webEmptyMessage =>
      'No pushed data yet.\nTurn on \"Push this device\" in QuotaLens on your computer, or run tokenbar collect.';

  @override
  String get desktopEmptyMessage =>
      'Add a DeepSeek, Kimi or OpenRouter account.\nEnter an official API key to query your balance directly.';

  @override
  String get mobileEmptyMessage =>
      'Add a DeepSeek, Kimi or OpenRouter account and enter an API key to query your balance directly.';

  @override
  String get serverSettings => 'Server settings';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get settingsBackground => 'Background';

  @override
  String get backgroundAurora => 'Aurora';

  @override
  String get backgroundSunset => 'Sunset';

  @override
  String get backgroundOcean => 'Ocean';

  @override
  String get backgroundForest => 'Forest';

  @override
  String get backgroundGraphite => 'Graphite';

  @override
  String get backgroundImage => 'Custom image';

  @override
  String get backgroundChooseImage => 'Choose image';

  @override
  String get backgroundChangeImage => 'Change image';

  @override
  String get backgroundRemoveImage => 'Remove image';

  @override
  String get backgroundDim => 'Overlay strength';

  @override
  String get backgroundDimHint =>
      'A stronger overlay keeps text readable; a weaker one lets the picture show.';

  @override
  String get backgroundImageFailed => 'This image could not be used';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get sectionRefresh => 'Refresh';

  @override
  String get autoRefreshInterval => 'Auto-refresh interval';

  @override
  String get autoRefreshIntervalHint => 'Backs off after repeated failures, up to 30 minutes';

  @override
  String refreshMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get sectionNotifications => 'Notifications';

  @override
  String get lowQuotaAlerts => 'Low-quota alerts';

  @override
  String get alertThresholds => 'Alert thresholds (remaining)';

  @override
  String get resetAlerts => 'Reset alerts';

  @override
  String get resetAlertsHint => 'Notify after a low quota resets';

  @override
  String get sectionSyncOptional => 'Server sync (optional)';

  @override
  String get sectionServer => 'Server';

  @override
  String syncEnabled(String mode) {
    return 'Enabled: $mode';
  }

  @override
  String get syncDisabled => 'Off';

  @override
  String get syncOptionalHint =>
      'The server is optional. You only need your own QuotaLens server to view this computer\'s quotas on a phone or in a browser.';

  @override
  String get syncDescLocal =>
      'Every account is queried directly from this device; no server needed.';

  @override
  String get syncDescServerWeb => 'Shows quota data that devices pushed to this server.';

  @override
  String get syncDescServerDesktop =>
      'Besides local accounts, shows accounts that other devices pushed to your self-hosted server.';

  @override
  String get syncDescPush =>
      'Pushes this device\'s results to your self-hosted server for phones and browsers, and also shows accounts from other devices on the server.';

  @override
  String get serverUrl => 'Server URL';

  @override
  String get accessToken => 'Access token';

  @override
  String get tokenHelperPush => 'Pushing requires the admin token (TOKENBAR_TOKEN)';

  @override
  String get tokenHelperRead => 'Read-only or admin token';

  @override
  String get deviceName => 'Device name';

  @override
  String get deviceNameHint => 'e.g. Office PC';

  @override
  String get savedSyncSettings => 'Sync settings saved';

  @override
  String get testConnection => 'Test connection';

  @override
  String get connectionOk => 'Connected';

  @override
  String connectionFailed(String error) {
    return 'Connection failed: $error';
  }

  @override
  String get sectionDataSources => 'Data sources';

  @override
  String get allowCliFallback => 'Allow Codex CLI fallback';

  @override
  String get allowCliFallbackHint =>
      'When the OAuth token expires, read usage through `codex app-server` (the CLI handles login refresh)';

  @override
  String get allowBrowserCookies => 'Read browser sign-ins automatically';

  @override
  String get allowBrowserCookiesHint =>
      'For services that sign in through a web page (Xiaomi MiMo, Cursor cookie accounts, Gemini), read the session cookies of your browser (Firefox, Chrome, Edge, Brave, ...). Read-only, only for that service, nothing is stored. Each account can switch to pasted cookies instead';

  @override
  String get allowClaudeRefresh => 'Let QuotaLens refresh the Claude token';

  @override
  String get allowClaudeRefreshHint =>
      'When the token expires, QuotaLens refreshes it and writes it back to ~/.claude/.credentials.json. Refreshing rotates the refresh token; Claude Code may need to sign in again. Off by default.';

  @override
  String get sectionDesktop => 'Desktop';

  @override
  String get launchAtStartup => 'Launch at startup';

  @override
  String get minimizeToTray => 'Minimize to tray when closing the window';

  @override
  String get hideDockIcon => 'Menu bar only (hide the Dock icon)';

  @override
  String get hideDockIconHint =>
      'Open the window or quit from the menu bar icon; ⌘Q is unavailable while the Dock icon is hidden.';

  @override
  String get trayDisplay => 'Show in tray';

  @override
  String get trayDisplayHint =>
      'The account whose remaining quota the tray icon (and macOS menu-bar title) shows.';

  @override
  String get trayDisplayAuto => 'Auto (most constrained)';

  @override
  String get sectionAbout => 'About';

  @override
  String get updateChecking => 'Checking…';

  @override
  String get upToDate => 'You\'re up to date';

  @override
  String newVersionAvailable(String tag) {
    return 'New version $tag available';
  }

  @override
  String get checkFailedRateLimit => 'Check failed: too many requests, try again later';

  @override
  String get checkFailedNetwork => 'Check failed: can\'t reach GitHub';

  @override
  String get checkFailedFormat => 'Check failed: GitHub returned data that could not be read';

  @override
  String get viewUpdate => 'View update';

  @override
  String get checkForUpdates => 'Check for updates';

  @override
  String get autoCheckUpdates => 'Check for updates at launch';

  @override
  String get autoCheckUpdatesHint =>
      'Only requests the latest version number from GitHub; no account or usage data is sent';

  @override
  String get projectHome => 'Project home';

  @override
  String get aboutBlurb =>
      'Official-API-first AI balance viewer (MIT, based on TokenBar). Queries only the official DeepSeek, Kimi/Moonshot and OpenRouter APIs, never reads local logins or browser cookies, and keeps API keys in the system secure store. The optional self-hosted server stores only balance snapshots, never keys.';

  @override
  String get updateNoNotes => 'No release notes for this version.';

  @override
  String currentVersion(String version) {
    return 'Current version $version';
  }

  @override
  String get skipThisVersion => 'Skip this version';

  @override
  String get goToDownload => 'Download';

  @override
  String get updateNow => 'Update now';

  @override
  String get updateDone => 'Done';

  @override
  String get openReleasePage => 'Open release page';

  @override
  String get updateDownloading => 'Downloading…';

  @override
  String updateDownloadingPercent(int percent) {
    return 'Downloading $percent%';
  }

  @override
  String get updateVerifying => 'Verifying the file…';

  @override
  String get updateInstalling => 'Starting the installer…';

  @override
  String get updateFailedNetwork => 'Download failed. Check your connection and try again.';

  @override
  String get updateFailedChecksum =>
      'The file did not match its checksum and was discarded. Try again, or download it from the release page.';

  @override
  String get updateFailedPermission =>
      'Allow QuotaLens to install apps in system settings, then come back and retry.';

  @override
  String get updateFailedLaunch =>
      'Could not start the installer. Please download it from the release page.';

  @override
  String updateSavedTo(String path) {
    return 'Downloaded and verified: $path\nFinish the installation by hand.';
  }

  @override
  String get usageNote =>
      'Usage is the percentage of each quota window used during that period. Different windows may count the same requests; pick the series to stack with the chips above.';

  @override
  String get historyNotEnough => 'Not enough history yet; it builds up with each refresh';

  @override
  String get metricUsage => 'Quota usage';

  @override
  String get metricCost => 'Cost';

  @override
  String get selectAtLeastOne => 'Select at least one item';

  @override
  String get noUsageChanges => 'No usage changes in this period';

  @override
  String get noCostChanges => 'No cost changes in this period';

  @override
  String get viewQuotaWindows => 'Quota';

  @override
  String get viewModels => 'Models';

  @override
  String get viewSpend => 'Spend';

  @override
  String get metricTokens => 'Tokens';

  @override
  String get seriesOther => 'Other';

  @override
  String get historyTotal => 'Total';

  @override
  String get historyEmptyTitle => 'No history yet';

  @override
  String get historyEmptyBody =>
      'History builds up over repeated refreshes. Keep the app running for a while and check back.';

  @override
  String historyEmptyModelBody(String source) {
    return 'Per-model usage is read from $source; nothing was recorded in this range.';
  }

  @override
  String modelNote(String source) {
    return 'Per-model usage is read from $source. Tokens include input, output and cache; providers may count them differently.';
  }

  @override
  String get modelSourceCursor => 'Cursor usage events';

  @override
  String get modelSourceCodex => 'Codex local logs';

  @override
  String get modelSourceLocal => 'local usage records';

  @override
  String get rangeDay => '24 hours';

  @override
  String get rangeWeek => '7 days';

  @override
  String get rangeMonth => '30 days';

  @override
  String get accountNotFound => 'Account not found';

  @override
  String get allQuotas => 'All quotas';

  @override
  String get usageHistory => 'Usage history';

  @override
  String historyLoadFailed(String error) {
    return 'Failed to load history: $error';
  }

  @override
  String get infoService => 'Service';

  @override
  String get infoPlan => 'Plan';

  @override
  String get infoAccount => 'Account';

  @override
  String get infoSource => 'Source';

  @override
  String get infoDevice => 'Device';

  @override
  String get infoUpdatedAt => 'Updated';

  @override
  String get infoLastError => 'Last error';

  @override
  String projectionRunsOut(String countdown) {
    return 'At this pace, runs out in about $countdown (before reset)';
  }

  @override
  String get exhaustedWaitingReset => 'Used up, waiting for reset';

  @override
  String projectedAtReset(String percent) {
    return 'At this pace, about $percent will be used by reset';
  }

  @override
  String get myAccounts => 'My accounts';

  @override
  String get dragToReorder => 'Drag to reorder';

  @override
  String get detectLocalLogins => 'Import API keys from environment';

  @override
  String get noNewLocalLogins => 'No matching environment variables found';

  @override
  String addedAccounts(String names) {
    return 'Added: $names';
  }

  @override
  String get noAccountsList => 'No accounts yet';

  @override
  String get serverAccounts => 'Accounts on the server';

  @override
  String get serverNotConfigured => 'Server not configured';

  @override
  String get noRemoteAccounts => 'No accounts pushed by other devices yet.';

  @override
  String get mobileAccountsHint =>
      'Enter an API key to query balances directly on your phone. To see accounts from your computer on your phone, turn on optional server sync in Settings.';

  @override
  String get defaultLogin => 'Default login';

  @override
  String defaultLoginAt(String home) {
    return 'Default login ($home)';
  }

  @override
  String get deleteAccountTitle => 'Delete account';

  @override
  String deleteAccountBody(String label) {
    return 'Delete “$label”? Its local history will be deleted too; CLI sign-ins are not affected.';
  }

  @override
  String get chooseService => 'Choose service';

  @override
  String get search => 'Search';

  @override
  String get serviceField => 'Service';

  @override
  String get displayName => 'Display name';

  @override
  String get editAccount => 'Edit account';

  @override
  String fillField(String label) {
    return 'Please enter $label';
  }

  @override
  String optionalField(String label) {
    return '$label (optional)';
  }

  @override
  String get cursorDataDirField => 'Cursor data directory (optional)';

  @override
  String get configDirField => 'Config directory (optional)';

  @override
  String get codexSignIn => 'Sign in with ChatGPT';

  @override
  String get codexSignInHint =>
      'Sign in to add another Codex account. To use an existing Codex login, enter its config directory below.';

  @override
  String get codexSignInPreparing => 'Preparing Codex sign-in…';

  @override
  String get codexSignInWaiting =>
      'Choose the ChatGPT account to add in your browser. If your main account is already signed in, copy the link and open it in another browser profile or a private window.';

  @override
  String get codexSignInBrowserFailed =>
      'Could not open the browser. Copy the link and open it manually.';

  @override
  String get codexSignInCopyLink => 'Copy sign-in link';

  @override
  String get codexSignInLinkCopied => 'Link copied';

  @override
  String get codexSignInTimedOut =>
      'The sign-in link expired. Close this window and start sign-in again.';

  @override
  String get codexSignInFailed =>
      'Codex sign-in did not finish. Check the account selected in your browser and try again.';

  @override
  String get codexCliMissing =>
      'Codex was not found. Install or update the official Codex desktop app or CLI.';

  @override
  String get codexResetCredits => 'Codex reset credits';

  @override
  String codexResetCount(int count) {
    return '$count available';
  }

  @override
  String codexResetExpiry(String date) {
    return 'Expires $date';
  }

  @override
  String get codexResetNoExpiry => 'No expiration date';

  @override
  String get codexResetExpired => 'Expired';

  @override
  String get codexResetDetailsMissing => 'OpenAI did not return all reset credit details.';

  @override
  String get codexResetUnavailable =>
      'Could not use the reset credit. Refresh quota and try again.';

  @override
  String get codexResetAccountChanged =>
      'The signed-in account changed. Refresh and verify the account before using a reset.';

  @override
  String get codexResetSignedOut => 'Sign in to a ChatGPT account to use this feature.';

  @override
  String get codexResetCreditUnavailable => 'This reset credit is no longer available.';

  @override
  String get codexResetUsageSettings => 'Open ChatGPT usage settings';

  @override
  String get codexResetBrowserFailed =>
      'Could not open the browser. Open Usage in ChatGPT settings.';

  @override
  String get codexResetUse => 'Use';

  @override
  String get codexResetUseTitle => 'Use this reset credit?';

  @override
  String codexResetUseBody(String account) {
    return 'Use one reset credit for $account. Eligible Codex allowances will be restored.';
  }

  @override
  String get codexResetUsing => 'Using the reset credit…';

  @override
  String get codexResetUsed => 'Reset credit used.';

  @override
  String get codexResetNothingToReset =>
      'Your usage does not need a reset. Your reset credit is still available.';

  @override
  String get codexResetUncertain =>
      'The reset result could not be confirmed. You can retry the same request.';

  @override
  String get codexResetRetry => 'Retry the same reset';

  @override
  String get homeDirHelper =>
      'Leave blank for the default directory; with several accounts, give each one its own directory';

  @override
  String envDetected(String names) {
    return 'Environment variable $names detected; can be left blank';
  }

  @override
  String get storedInKeychain => 'Stored in the system secure storage';

  @override
  String get savedKeepUnchanged => 'Saved; leave blank to keep unchanged';

  @override
  String quotaResetTitle(String name, String window) {
    return '$name · $window quota reset';
  }

  @override
  String quotaResetBody(String remaining) {
    return 'Now $remaining left';
  }

  @override
  String lowQuotaTitle(String name, String window) {
    return '$name · $window quota low';
  }

  @override
  String lowQuotaBody(String remaining) {
    return '$remaining left';
  }

  @override
  String lowQuotaBodyWithReset(String remaining, String countdown) {
    return '$remaining left, resets in $countdown';
  }

  @override
  String get notificationChannelName => 'Quota alerts';

  @override
  String get notificationChannelDescription => 'Low-quota and reset alerts';

  @override
  String widgetUpdatedAt(String time) {
    return 'Updated $time';
  }

  @override
  String get sectionEnv => 'Environment variables';

  @override
  String get envHint => 'Inject auth variables for CLI services';

  @override
  String get envHintDetail =>
      'For example BAILIAN_ACCESS_KEY_ID / BAILIAN_ACCESS_KEY_SECRET (Alibaba) or ARKCLI_AGENT_PLAN_API_KEY (Volcengine). Values live only in the system secure store and are redacted from logs and errors.';

  @override
  String get envAdd => 'Add';

  @override
  String get envEmpty =>
      'No environment variables yet. CLI services (Volcengine arkcli, Alibaba bl) can be authenticated here.';

  @override
  String get envKey => 'Variable name';

  @override
  String get envValue => 'Variable value';

  @override
  String get envEdit => 'Edit environment variable';

  @override
  String get sectionLinuxEnv => 'Linux environment (Android)';

  @override
  String get alpineMirror => 'Alpine mirror';

  @override
  String get alpineMirrorHint =>
      'The apk mirror used by the Android proot environment to install Node/CLI. Defaults to USTC; you can pick another or enter a custom URL.';

  @override
  String get alpineMirrorCustom => 'Custom';

  @override
  String get alpineMirrorSave => 'Save mirror';

  @override
  String get alpineMirrorSaved => 'Mirror saved';

  @override
  String get linuxEnvTest => 'Test Linux environment';

  @override
  String get linuxEnvTesting =>
      'Preparing the Linux environment; the first run takes about 2–5 minutes…';

  @override
  String get linuxEnvTestResult => 'Linux environment self-test';

  @override
  String get linuxEnvNoOutput => '(no output)';

  @override
  String get linuxEnvTerminalTitle => 'Linux terminal';

  @override
  String get linuxEnvTerminalHint =>
      'apk add <pkg> installs, apk del <pkg> removes; vi and top work too';

  @override
  String get linuxEnvTerminal => 'Open Linux terminal';

  @override
  String get linuxEnvTerminalClear => 'Clear';

  @override
  String get linuxEnvTerminalStarting => 'Preparing the proot environment…';

  @override
  String get linuxEnvTerminalError => 'The terminal could not start';

  @override
  String get linuxEnvTerminalRetry => 'Retry';

  @override
  String get linuxEnvTerminalRestart => 'Restart';

  @override
  String linuxEnvTerminalExited(int code) {
    return 'Session ended (exit code $code)';
  }

  @override
  String get linuxEnvCheckUpdates => 'Check CLI updates';

  @override
  String get linuxEnvUpgrade => 'Upgrade CLIs';

  @override
  String get linuxEnvUpdating => 'Working, please wait…';

  @override
  String get linuxEnvUpdateResult => 'CLI updates';

  @override
  String get sectionWebdav => 'WebDAV backup';

  @override
  String get webdavHint =>
      'Encrypt your accounts and settings into a backup on your own WebDAV (Jianguoyun, Nextcloud, …). History is not backed up and the backup password is never stored.';

  @override
  String get webdavUrl => 'WebDAV URL';

  @override
  String get webdavUrlHint => 'e.g. https://dav.jianguoyun.com/dav';

  @override
  String get webdavUsername => 'User name';

  @override
  String get webdavPassword => 'WebDAV password';

  @override
  String get webdavPasswordHint => 'Kept in the system secure store only.';

  @override
  String get webdavSave => 'Save configuration';

  @override
  String get webdavSaved => 'WebDAV configuration saved';

  @override
  String get webdavUrlRequired => 'Enter and save a WebDAV URL first';

  @override
  String get backupToWebdav => 'Back up to WebDAV';

  @override
  String get backupPasswordTitle => 'Choose a backup password';

  @override
  String get restorePasswordTitle => 'Enter the backup password';

  @override
  String get backupPassword => 'Backup password';

  @override
  String get confirmBackupPassword => 'Repeat the password';

  @override
  String get backupPasswordEmpty => 'The password must not be empty';

  @override
  String get passwordsDoNotMatch => 'The two passwords do not match';

  @override
  String get confirm => 'Confirm';

  @override
  String get backupUploading => 'Uploading the backup…';

  @override
  String get backupDone => 'Backup completed';

  @override
  String get backupFailed => 'Backup failed';

  @override
  String get restoreFromWebdav => 'Restore from WebDAV';

  @override
  String get restoreLoading => 'Reading the backup list…';

  @override
  String get restorePickFile => 'Choose a backup file';

  @override
  String get restoreNoFiles => 'No backup files found';

  @override
  String get restoreDownloading => 'Restoring…';

  @override
  String get restoreReportTitle => 'Restore result';

  @override
  String restoreReportRestored(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Restored $count accounts',
      one: 'Restored 1 account',
      zero: 'Restored 0 accounts',
    );
    return '$_temp0';
  }

  @override
  String get restoreReportSettings => 'Settings restored';

  @override
  String restoreReportSkipped(String item) {
    return 'Skipped: $item';
  }

  @override
  String get restoreNothing => 'Nothing to restore';

  @override
  String get webdavActionFailed => 'Action failed';

  @override
  String get backupTitle => 'Backup & restore';

  @override
  String get backupSubtitle => 'Encrypted local and WebDAV backups';

  @override
  String get backupRoot => 'Backups';

  @override
  String backupLocalGroup(int count) {
    return 'Local backups ($count)';
  }

  @override
  String backupWebdavGroup(int count) {
    return 'WebDAV backups ($count)';
  }

  @override
  String get backupNewLocal => 'New local backup';

  @override
  String get backupImportFile => 'Import from file';

  @override
  String get backupRefresh => 'Refresh';

  @override
  String get backupLoading => 'Reading backups…';

  @override
  String get backupEmptyLocal =>
      'No local backups yet. Use “New local backup” above to create the first one.';

  @override
  String get backupEmptyWebdav => 'No backup files on the WebDAV server yet.';

  @override
  String get backupActions => 'More actions';

  @override
  String get backupRestore => 'Restore';

  @override
  String get backupExportFile => 'Export to file';

  @override
  String get backupDownloadLocal => 'Download to device';

  @override
  String get backupDelete => 'Delete';

  @override
  String get backupDeleteTitle => 'Delete backup';

  @override
  String backupDeleteBody(String name) {
    return 'Delete “$name”? This cannot be undone.';
  }

  @override
  String backupDeleted(String name) {
    return 'Deleted $name';
  }

  @override
  String backupSaved(String name) {
    return 'Backup saved: $name';
  }

  @override
  String backupImportDone(String name) {
    return 'Backup imported: $name';
  }

  @override
  String get backupRestoreConfirmTitle => 'Restore backup';

  @override
  String get backupRestoreConfirmBody =>
      'Restoring replaces the current accounts and settings with the ones in the backup and cannot be undone. Continue?';

  @override
  String get backupExporting => 'Exporting…';

  @override
  String get backupExportTitle => 'Export backup';

  @override
  String get backupImportFailed => 'Could not read the selected file';

  @override
  String backupExportDone(String path) {
    return 'Exported to $path';
  }

  @override
  String backupExportFallback(String path) {
    return 'This platform cannot pick a save location; the backup is at: $path';
  }

  @override
  String backupExportSavedLocal(String name) {
    return 'Saved to local backups: $name';
  }

  @override
  String get backupDownloading => 'Downloading…';

  @override
  String backupDownloaded(String name) {
    return 'Downloaded to local backups: $name';
  }

  @override
  String get backupUnsupported => 'Local backups are not supported on this platform';

  @override
  String get backupFileNameInvalid => 'Invalid backup file name';

  @override
  String get backupActionFailed => 'Action failed, please try again';

  @override
  String get linuxEnvTerminalWelcome =>
      'QuotaLens Linux (Alpine) — connected to a real pty; apk, vi and top work.';
}
