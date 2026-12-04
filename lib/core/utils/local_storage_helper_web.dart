import 'dart:js_interop';

@JS('window.localStorage')
external _JSStorage? get _localStorage;

extension type _JSStorage(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
  external void removeItem(String key);
}

String? readLocalStorageImpl(String key) {
  try {
    return _localStorage?.getItem(key);
  } catch (_) {
    return null;
  }
}

bool writeLocalStorageImpl(String key, String value) {
  try {
    _localStorage?.setItem(key, value);
    return true;
  } catch (_) {
    return false;
  }
}

void removeLocalStorageImpl(String key) {
  try {
    _localStorage?.removeItem(key);
  } catch (_) {}
}
