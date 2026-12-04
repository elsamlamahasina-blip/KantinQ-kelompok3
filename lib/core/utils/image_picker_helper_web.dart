import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

@JS('document')
external _JSDocument get _document;

@JS('URL')
external _JSURL get _url;

extension type _JSDocument(JSObject _) implements JSObject {
  external _JSInputElement createElement(String tagName);
}

extension type _JSURL(JSObject _) implements JSObject {
  external String createObjectURL(_JSFile file);
  external void revokeObjectURL(String url);
}

extension type _JSInputElement(JSObject _) implements JSObject {
  external set type(String value);
  external set accept(String value);
  external set multiple(bool value);
  external set onchange(JSFunction? value);
  external set oncancel(JSFunction? value);
  external _JSFileList? get files;
  external void click();
}

extension type _JSFileList(JSObject _) implements JSObject {
  external int get length;
  external _JSFile? item(int index);
}

extension type _JSFile(JSObject _) implements JSObject {
  external String get name;
  external int get size;
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

@JS('Image')
extension type _JSImage._(JSObject _) implements JSObject {
  external factory _JSImage();
  external set src(String value);
  external set onload(JSFunction? value);
  external set onerror(JSFunction? value);
  external int get width;
  external int get height;
}

extension type _JSCanvasElement(JSObject _) implements JSObject {
  external set width(int value);
  external set height(int value);
  external _JSContext2D? getContext(String contextId);
  external String toDataURL(String type, double quality);
}

extension type _JSContext2D(JSObject _) implements JSObject {
  external void drawImage(_JSImage image, int dx, int dy, int dWidth, int dHeight);
}

bool get isDeviceImagePickerSupportedImpl => true;

Future<Uint8List?> _compressImageFile(_JSFile file) async {
  final completer = Completer<Uint8List?>();
  String? objectUrl;
  try {
    final createdUrl = _url.createObjectURL(file);
    objectUrl = createdUrl;
    final img = _JSImage();

    void cleanup() {
      img.onload = null;
      img.onerror = null;
      final urlToRevoke = objectUrl;
      if (urlToRevoke != null) {
        _url.revokeObjectURL(urlToRevoke);
        objectUrl = null;
      }
    }

    img.onerror = ((JSAny? _) {
      cleanup();
      if (!completer.isCompleted) completer.complete(null);
    }).toJS;

    img.onload = ((JSAny? _) {
      try {
        const maxDim = 720;
        var targetW = img.width;
        var targetH = img.height;
        if (targetW <= 0 || targetH <= 0) {
          cleanup();
          if (!completer.isCompleted) completer.complete(null);
          return;
        }
        if (targetW > maxDim || targetH > maxDim) {
          if (targetW >= targetH) {
            targetH = (targetH * maxDim / targetW).round();
            targetW = maxDim;
          } else {
            targetW = (targetW * maxDim / targetH).round();
            targetH = maxDim;
          }
        }

        final canvas = _document.createElement('canvas') as _JSCanvasElement;
        canvas.width = targetW;
        canvas.height = targetH;
        final ctx = canvas.getContext('2d');
        if (ctx == null) {
          cleanup();
          if (!completer.isCompleted) completer.complete(null);
          return;
        }
        ctx.drawImage(img, 0, 0, targetW, targetH);
        final dataUrl = canvas.toDataURL('image/jpeg', 0.72);
        final commaIdx = dataUrl.indexOf(',');
        if (commaIdx < 0) {
          cleanup();
          if (!completer.isCompleted) completer.complete(null);
          return;
        }
        final compressedBytes = base64Decode(dataUrl.substring(commaIdx + 1));
        cleanup();
        if (!completer.isCompleted) completer.complete(compressedBytes);
      } catch (_) {
        cleanup();
        if (!completer.isCompleted) completer.complete(null);
      }
    }).toJS;

    img.src = createdUrl;
  } catch (_) {
    final urlToRevoke = objectUrl;
    if (urlToRevoke != null) {
      _url.revokeObjectURL(urlToRevoke);
    }
    if (!completer.isCompleted) completer.complete(null);
  }
  return completer.future;
}

Future<({Uint8List bytes, String name})?> pickImageBytesImpl() async {
  final completer = Completer<({Uint8List bytes, String name})?>();
  final input = _document.createElement('input');
  input.type = 'file';
  input.accept = 'image/*';
  input.multiple = false;

  void finish(({Uint8List bytes, String name})? value) {
    input.onchange = null;
    input.oncancel = null;
    if (!completer.isCompleted) {
      completer.complete(value);
    }
  }

  input.oncancel = ((JSAny? _) {
    finish(null);
  }).toJS;

  Future<void> handleFileChange() async {
    try {
      final files = input.files;
      if (files == null || files.length == 0) {
        finish(null);
        return;
      }
      final file = files.item(0);
      if (file == null) {
        finish(null);
        return;
      }
      // Allow up to 12 MB raw phone photos, then compress via canvas
      if (file.size > 12 * 1024 * 1024) {
        finish(null);
        return;
      }

      if (file.size > 150 * 1024) {
        final compressed = await _compressImageFile(file);
        if (compressed != null && compressed.isNotEmpty) {
          finish((bytes: compressed, name: file.name));
          return;
        }
      }

      final buffer = await file.arrayBuffer().toDart;
      final bytes = buffer.toDart.asUint8List();
      finish((bytes: bytes, name: file.name));
    } catch (_) {
      finish(null);
    }
  }

  input.onchange = ((JSAny? _) {
    unawaited(handleFileChange());
  }).toJS;

  input.click();
  return completer.future;
}
