String? _token;

String? readAuthTokenImpl() => _token;

void writeAuthTokenImpl(String? token) => _token = token;

bool _ready = false;

bool readAccountReadyImpl() => _ready;

void setAccountReadyImpl(bool ready) => _ready = ready;

Future<void> initAuthTokenStoreImpl() async {}
