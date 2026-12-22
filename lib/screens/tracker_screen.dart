import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../app_state.dart';

/// Shows the existing tracker website. It has its own login, and the
/// WebView keeps the session cookie between launches.
class TrackerScreen extends StatefulWidget {
  const TrackerScreen({super.key, required this.state});
  final AppState state;

  @override
  State<TrackerScreen> createState() => _TrackerScreenState();
}

class _TrackerScreenState extends State<TrackerScreen> {
  final controller = WebViewController()..setJavaScriptMode(JavaScriptMode.unrestricted);
  String? loaded;

  @override
  Widget build(BuildContext context) {
    final url = widget.state.baseUrl;
    if (url.isEmpty) return const Center(child: Text('Set the tracker URL in Settings'));
    if (loaded != url) {
      loaded = url;
      controller.loadRequest(Uri.parse(url));
    }
    return RefreshIndicator(
      onRefresh: controller.reload,
      child: WebViewWidget(controller: controller),
    );
  }
}
