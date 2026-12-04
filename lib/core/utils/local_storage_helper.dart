import 'local_storage_helper_stub.dart'
    if (dart.library.js_interop) 'local_storage_helper_web.dart' as impl;

String? readLocalStorage(String key) => impl.readLocalStorageImpl(key);

bool writeLocalStorage(String key, String value) =>
    impl.writeLocalStorageImpl(key, value);

void removeLocalStorage(String key) => impl.removeLocalStorageImpl(key);
