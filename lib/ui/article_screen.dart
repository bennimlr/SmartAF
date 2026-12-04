import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/news.dart';
import 'common.dart';

bool get _hasWebView =>
    !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.macOS);

/// Opens a news article inside the app (Android, Mac); elsewhere in the browser.
Future<void> openArticle(BuildContext context, NewsItem item) => openPage(context, item.link, title: item.sourceName);

/// Opens any page inside the app where possible.
Future<void> openPage(BuildContext context, Uri url, {String? title}) async {
  if (!_hasWebView) return openLink(context, url);
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ArticleScreen(url: url, title: title ?? url.host),
    ),
  );
}

class ArticleScreen extends StatefulWidget {
  const ArticleScreen({super.key, required this.url, required this.title});
  final Uri url;
  final String title;

  @override
  State<ArticleScreen> createState() => _ArticleScreenState();
}

class _ArticleScreenState extends State<ArticleScreen> {
  late final WebViewController _web;
  int _progress = 0;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(onProgress: (p) => mounted ? setState(() => _progress = p) : null))
      ..loadRequest(widget.url);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(tooltip: 'Neu laden', icon: const Icon(Icons.refresh), onPressed: () => _web.reload()),
          IconButton(
            tooltip: 'Im Browser öffnen',
            icon: const Icon(Icons.open_in_browser),
            onPressed: () async {
              final current = await _web.currentUrl();
              if (context.mounted) await openLink(context, Uri.parse(current ?? '${widget.url}'));
            },
          ),
        ],
        bottom: _progress < 100
            ? PreferredSize(
                preferredSize: const Size.fromHeight(2),
                child: LinearProgressIndicator(value: _progress / 100, minHeight: 2),
              )
            : null,
      ),
      body: WebViewWidget(controller: _web),
    );
  }
}
