import 'package:dona_galleta/core/share.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('productShareMessage', () {
    test('the name, then the product page, slug encoded', () {
      final message = productShareMessage(
        name: 'Cojín Nube & Estrella',
        slug: 'cojín nube/30',
      );
      final lines = message.split('\n');
      expect(lines, hasLength(2));
      expect(
        lines.first,
        'Mira lo que he visto en Doña Galleta: Cojín Nube & Estrella',
      );
      expect(lines.last, endsWith('/product/coj%C3%ADn%20nube%2F30'));
      expect(Uri.parse(lines.last).pathSegments, ['product', 'cojín nube/30']);
    });

    test('a plain slug is left as it is', () {
      expect(
        productShareMessage(name: 'Chupetero', slug: 'chupetero'),
        endsWith('/product/chupetero'),
      );
    });
  });

  test('the wa.me link carries the whole message, percent-encoded', () {
    const message = 'Mira: Cojín & Nube\nhttps://shop.test/product/a%20b';
    final url = whatsAppShareUrl(message);
    expect(url.scheme, 'https');
    expect(url.host, 'wa.me');
    expect(url.queryParameters['text'], message);
    // Spaces as %20 (not +) and the ampersand escaped, so it isn't cut.
    expect(url.toString(), contains('Mira%3A%20Coj%C3%ADn%20%26%20Nube%0A'));
    expect(url.toString(), isNot(contains('+')));
  });
}
