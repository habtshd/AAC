import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Opens the browser file chooser filtered to `audio/*` and returns a
/// `data:audio/...;base64,...` URI (or an error message if empty / > [maxBytes]).
Future<({String? dataUrl, String? error})> pickWebAudioDataUrl({
  int maxBytes = 10 * 1024 * 1024,
}) async {
  final doc = globalContext['document'] as JSObject?;
  if (doc == null) return (dataUrl: null, error: null);

  final body = doc.getProperty<JSObject?>('body'.toJS);
  final input = doc.callMethod<JSObject>('createElement'.toJS, 'input'.toJS);
  input.setProperty('type'.toJS, 'file'.toJS);
  input.setProperty('accept'.toJS, 'audio/*'.toJS);
  final style = input.getProperty<JSObject?>('style'.toJS);
  style?.setProperty('display'.toJS, 'none'.toJS);

  body?.callMethod('appendChild'.toJS, input);

  final completer = Completer<({String? dataUrl, String? error})>();

  void finish(({String? dataUrl, String? error}) result) {
    if (!completer.isCompleted) {
      completer.complete(result);
    }
    try {
      input.callMethod('remove'.toJS);
    } catch (_) {}
  }

  input.callMethod(
    'addEventListener'.toJS,
    'cancel'.toJS,
    ((JSAny? _) => finish((dataUrl: null, error: null))).toJS,
  );

  input.callMethod(
    'addEventListener'.toJS,
    'change'.toJS,
    ((JSAny? _) {
      final files = input.getProperty<JSObject?>('files'.toJS);
      final file = files?.callMethod<JSObject?>('item'.toJS, 0.toJS);
      if (file == null) {
        finish((dataUrl: null, error: null));
        return;
      }

      final size = file.getProperty<JSNumber?>('size'.toJS)?.toDartInt ?? 0;
      if (size <= 0) {
        finish((dataUrl: null, error: 'Audio file is empty or corrupt.'));
        return;
      }
      if (size > maxBytes) {
        finish((
          dataUrl: null,
          error: 'Audio file is too large (maximum 10 MB allowed).',
        ));
        return;
      }

      final readerCtor = globalContext.getProperty<JSFunction>('FileReader'.toJS);
      final reader = readerCtor.callAsConstructor<JSObject>();

      reader.callMethod(
        'addEventListener'.toJS,
        'load'.toJS,
        ((JSAny? _) {
          final res = reader.getProperty<JSString?>('result'.toJS)?.toDart;
          finish((dataUrl: res, error: res == null ? 'Could not read audio file.' : null));
        }).toJS,
      );

      reader.callMethod(
        'addEventListener'.toJS,
        'error'.toJS,
        ((JSAny? _) {
          finish((dataUrl: null, error: 'Could not read the audio file.'));
        }).toJS,
      );

      reader.callMethod('readAsDataURL'.toJS, file);
    }).toJS,
  );

  input.callMethod('click'.toJS);
  return completer.future;
}
