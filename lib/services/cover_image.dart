import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Lado máximo de una portada guardada en el archivo: nítida en pantalla
/// completa sin inflar demasiado el tamaño de la canción.
const kCoverSize = 1000;

/// [prepareCover] en otro isolate, para no trabar la pantalla con una foto grande.
///
/// Debe ser una función de nivel superior: un closure creado dentro de un
/// método de instancia (por ejemplo, de un State) puede llevarse `this`, y
/// el envío al otro isolate falla con "object is unsendable".
Future<Uint8List> prepareCoverInBackground(Uint8List bytes) => Isolate.run(() => prepareCover(bytes));

/// Ajusta una imagen descargada para usarla como portada.
///
/// - Si es más ancha que alta (o al revés) se recorta al centro en cuadrado.
/// - Si mide más de [maxSize], se reduce con interpolación cúbica.
/// - Se guarda como JPEG de calidad 92. Si ya era un JPEG cuadrado del
///   tamaño correcto, se devuelve sin tocar para no perder calidad.
///
/// Lanza [FormatException] si los bytes no son una imagen.
Uint8List prepareCover(Uint8List bytes, {int maxSize = kCoverSize}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('No es una imagen válida');
  var image = decoded;

  final isJpeg = bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
  if (isJpeg && image.width == image.height && image.width <= maxSize) return bytes;

  if (image.width != image.height) {
    final side = image.width < image.height ? image.width : image.height;
    image = img.copyCrop(
      image,
      x: (image.width - side) ~/ 2,
      y: (image.height - side) ~/ 2,
      width: side,
      height: side,
    );
  }
  if (image.width > maxSize) {
    image = img.copyResize(image, width: maxSize, height: maxSize, interpolation: img.Interpolation.cubic);
  }
  // JPEG no tiene transparencia: se pone sobre fondo negro.
  if (image.hasAlpha) {
    final background = img.Image(width: image.width, height: image.height)..clear(img.ColorRgb8(0, 0, 0));
    image = img.compositeImage(background, image);
  }
  return img.encodeJpg(image, quality: 92);
}
