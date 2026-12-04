final Map<String, String> _memoryStorage = <String, String>{};

String? readLocalStorageImpl(String key) => _memoryStorage[key];

bool writeLocalStorageImpl(String key, String value) {
  _memoryStorage[key] = value;
  return true;
}

void removeLocalStorageImpl(String key) {
  _memoryStorage.remove(key);
}
