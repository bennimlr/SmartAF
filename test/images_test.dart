import 'package:flutter_test/flutter_test.dart';
import 'package:smartaf/models/news.dart';
import 'package:smartaf/services/feed_parser.dart';
import 'package:smartaf/services/image_resolver.dart';
import 'package:smartaf/ui/today_screen.dart';

void main() {
  test('picks the widest media:content image', () {
    const rss = '''<rss xmlns:media="http://search.yahoo.com/mrss/"><channel><item>
      <title>T</title><link>https://ex.org/a</link>
      <media:content url="https://img.ex.org/small.jpg" width="200" medium="image"/>
      <media:content url="https://img.ex.org/big.jpg" width="1200" medium="image"/>
      <media:content url="https://img.ex.org/clip.mp4" type="video/mp4"/>
    </item></channel></rss>''';
    expect(parseFeed(rss).single.image.toString(), 'https://img.ex.org/big.jpg');
  });

  test('uses image enclosures and media:thumbnail', () {
    const rss = '''<rss xmlns:media="http://search.yahoo.com/mrss/"><channel>
      <item><title>A</title><link>https://ex.org/a</link><enclosure url="https://ex.org/a.jpg" type="image/jpeg"/></item>
      <item><title>B</title><link>https://ex.org/b</link><enclosure url="https://ex.org/b.mp3" type="audio/mpeg"/></item>
      <item><title>C</title><link>https://ex.org/c</link><media:thumbnail url="https://ex.org/c.jpg"/></item>
    </channel></rss>''';
    final items = parseFeed(rss);
    expect(items[0].image.toString(), 'https://ex.org/a.jpg');
    expect(items[1].image, isNull);
    expect(items[2].image.toString(), 'https://ex.org/c.jpg');
  });

  test('falls back to the first <img> in the HTML teaser, resolving relative URLs', () {
    const rss = '''<rss><channel><item><title>T</title><link>https://ex.org/news/1</link>
      <description><![CDATA[<p><img src="/pics/1.jpg?w=800&amp;h=450"> Text</p>]]></description>
    </item></channel></rss>''';
    final item = parseFeed(rss).single;
    expect(item.image.toString(), 'https://ex.org/pics/1.jpg?w=800&h=450');
    expect(item.teaser, 'Text');
  });

  test('reads og:image, else twitter:image, from page HTML', () {
    expect(metaImage('<head><meta content="https://x/og.jpg" property="og:image"></head>'), 'https://x/og.jpg');
    expect(metaImage("<meta name='twitter:image' content='https://x/tw.jpg'>"), 'https://x/tw.jpg');
    expect(
      metaImage(
        '<meta name="twitter:image" content="https://x/tw.jpg"><meta property="og:image" content="https://x/og.jpg">',
      ),
      'https://x/og.jpg',
    );
    expect(metaImage('<p>nichts</p>'), isNull);
  });

  test('front page: at most two per outlet, a photo story first', () {
    NewsItem item(String source, int n, {bool photo = false}) => NewsItem(
      title: '$source $n',
      link: Uri.parse('https://ex.org/$source/$n'),
      sourceName: source,
      image: photo ? Uri.parse('https://ex.org/$n.jpg') : null,
    );
    final top = topStories([
      item('ORF', 1),
      item('ORF', 2),
      item('ORF', 3),
      item('FT', 1, photo: true),
      item('BBC', 1),
    ], count: 4);
    expect(top.map((i) => i.title), ['FT 1', 'ORF 1', 'ORF 2', 'BBC 1']);
  });
}
