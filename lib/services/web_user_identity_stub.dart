String? _adopted;

/// Native installs have no browser storage: the id the server assigned is kept
/// by `DeviceIdentity`, and `'local_user'` is used until one exists.
String getWebUserIdImpl() => _adopted ?? 'local_user';

Future<void> ensureWebUserIdImpl() async {}

void adoptDeviceUserIdImpl(String id) => _adopted = id;

void forgetDeviceUserIdImpl() => _adopted = null;
