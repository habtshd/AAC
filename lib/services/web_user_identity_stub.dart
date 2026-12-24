String getWebUserIdImpl() => 'local_user';

Future<void> ensureWebUserIdImpl() async {}

String getInstallIdImpl() => '';

void setWebUserIdImpl(String id) {}

void reloadAppImpl() {}

// The automatic-account prompt is web only.
bool _promptShown = false;

bool wasAccountPromptShownImpl() => _promptShown;

void markAccountPromptShownImpl() => _promptShown = true;
