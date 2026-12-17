import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:x_browser/screens/lock/pin_lock_screen.dart';
import 'package:x_browser/services/auth_service.dart';

class _QuickBookmark {
  const _QuickBookmark({
    required this.title,
    required this.url,
    required this.color,
    this.icon,
    this.monogram,
  }) : assert(icon != null || monogram != null);

  final String title;
  final String url;
  final Color color;
  final IconData? icon;
  final String? monogram;
}

class XBrowserScreen extends StatefulWidget {
  const XBrowserScreen({
    super.key,
    required this.authService,
    required this.biometricEnabled,
    required this.nightModeEnabled,
    required this.onToggleNightMode,
    required this.onUnlocked,
    required this.onSuppressedChanged,
  });

  final AuthService authService;
  final bool biometricEnabled;
  final bool nightModeEnabled;
  final ValueChanged<bool> onToggleNightMode;
  final VoidCallback onUnlocked;
  final ValueChanged<bool> onSuppressedChanged;

  @override
  State<XBrowserScreen> createState() => _XBrowserScreenState();
}

class _XBrowserScreenState extends State<XBrowserScreen> {
  static const List<_QuickBookmark> _bookmarks = [
    _QuickBookmark(
      title: '百度',
      url: 'https://www.baidu.com',
      monogram: '百',
      color: Color(0xFF2932E1),
    ),
    _QuickBookmark(
      title: '淘宝',
      url: 'https://m.taobao.com',
      monogram: '淘',
      color: Color(0xFFFF5000),
    ),
    _QuickBookmark(
      title: 'IT之家',
      url: 'https://m.ithome.com',
      monogram: 'IT',
      color: Color(0xFFD22222),
    ),
    _QuickBookmark(
      title: 'GitHub',
      url: 'https://github.com',
      icon: Icons.code,
      color: Color(0xFF24292F),
    ),
    _QuickBookmark(
      title: 'Bing',
      url: 'https://cn.bing.com',
      icon: Icons.travel_explore,
      color: Color(0xFF008373),
    ),
    _QuickBookmark(
      title: 'Google',
      url: 'https://www.google.com',
      monogram: 'G',
      color: Color(0xFF4285F4),
    ),
  ];

  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _homeSearchController = TextEditingController();

  WebViewController? _webViewController;
  bool _showingWebView = false;
  bool _canGoBack = false;
  bool _canGoForward = false;
  int _progress = 0;
  String _currentUrl = '';

  @override
  void dispose() {
    _addressController.dispose();
    _homeSearchController.dispose();
    super.dispose();
  }

  WebViewController _ensureWebController() {
    if (_webViewController != null) return _webViewController!;
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onPageStarted: (url) {
            if (mounted) {
              setState(() {
                _currentUrl = url;
                _addressController.text = url;
              });
            }
          },
          onPageFinished: (url) async {
            final back = await _webViewController?.canGoBack() ?? false;
            final forward = await _webViewController?.canGoForward() ?? false;
            if (!mounted) return;
            setState(() {
              _currentUrl = url;
              _addressController.text = url;
              _canGoBack = back;
              _canGoForward = forward;
              _progress = 100;
            });
          },
        ),
      );
    _webViewController = controller;
    return controller;
  }

  Future<void> _handleInputSubmit(String rawInput) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return;

    final candidatePin = AuthService.extractBrowserTriggerPin(trimmed);
    if (candidatePin != null) {
      final matched = await widget.authService.verifyPin(candidatePin);
      if (matched) {
        _addressController.clear();
        _homeSearchController.clear();
        if (mounted) {
          FocusScope.of(context).unfocus();
          widget.onUnlocked();
        }
        return;
      }
    }

    _navigateTo(trimmed);
  }

  void _navigateTo(String queryOrUrl) {
    final targetUrl = _normalizeUrlOrSearch(queryOrUrl);
    FocusScope.of(context).unfocus();
    final controller = _ensureWebController();
    setState(() {
      _showingWebView = true;
      _currentUrl = targetUrl;
      _addressController.text = targetUrl;
      _progress = 10;
    });
    controller.loadRequest(Uri.parse(targetUrl));
  }

  String _normalizeUrlOrSearch(String input) {
    final trimmed = input.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final looksLikeDomain =
        !trimmed.contains(' ') && trimmed.contains('.') && trimmed.length > 3;
    if (looksLikeDomain) {
      return 'https://$trimmed';
    }
    return 'https://cn.bing.com/search?q=${Uri.encodeQueryComponent(trimmed)}';
  }

  Future<void> _openPinModal() async {
    final unlocked = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PinLockScreen(
          authService: widget.authService,
          biometricEnabled: widget.biometricEnabled,
          onSuppressedChanged: widget.onSuppressedChanged,
        ),
      ),
    );
    if (unlocked == true && mounted) {
      widget.onUnlocked();
    }
  }

  void _goHome() {
    setState(() {
      _showingWebView = false;
      _addressController.clear();
      _progress = 0;
    });
  }

  Future<void> _goBack() async {
    if (_showingWebView && await (_webViewController?.canGoBack() ?? Future.value(false))) {
      await _webViewController?.goBack();
    } else if (_showingWebView) {
      _goHome();
    }
  }

  Future<void> _goForward() async {
    if (_showingWebView && await (_webViewController?.canGoForward() ?? Future.value(false))) {
      await _webViewController?.goForward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNight = widget.nightModeEnabled;
    final browserTheme = isNight
        ? ThemeData.dark(useMaterial3: true)
        : ThemeData(
            colorSchemeSeed: const Color(0xFF1A73E8),
            useMaterial3: true,
          );
    final scaffoldBg =
        isNight ? const Color(0xFF11141A) : const Color(0xFFF6F8FA);

    return Theme(
      data: browserTheme,
      child: Scaffold(
        backgroundColor: scaffoldBg,
        body: SafeArea(
          child: Column(
            children: [
              _buildTopBar(browserTheme, isNight),
              if (_showingWebView && _progress > 0 && _progress < 100)
                LinearProgressIndicator(value: _progress / 100.0, minHeight: 2),
              Expanded(
                child: _showingWebView && _webViewController != null
                    ? WebViewWidget(controller: _webViewController!)
                    : _buildStartPage(browserTheme, isNight),
              ),
              _buildBottomBar(browserTheme, isNight),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(ThemeData theme, bool isNight) {
    final barBg = isNight ? const Color(0xFF181C24) : Colors.white;
    final borderColor = isNight ? Colors.white12 : Colors.grey.shade200;
    final inputFill =
        isNight ? const Color(0xFF232833) : const Color(0xFFF0F2F5);
    final iconColor = isNight ? Colors.white70 : Colors.grey.shade600;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: barBg,
        border: Border(
          bottom: BorderSide(color: borderColor),
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onLongPress: _openPinModal,
            onTap: _goHome,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Image.asset(
                'assets/images/x_browser_icon.png',
                width: 34,
                height: 34,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            key: const Key('browser_theme_toggle'),
            onPressed: () => widget.onToggleNightMode(!isNight),
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            icon: Icon(
              isNight ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              size: 20,
              color: isNight ? Colors.amberAccent : Colors.blueGrey.shade700,
            ),
            tooltip: isNight ? '切换白天模式' : '切换夜间模式',
          ),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              key: const Key('browser_address_input'),
              controller: _addressController,
              textInputAction: TextInputAction.go,
              onSubmitted: _handleInputSubmit,
              decoration: InputDecoration(
                hintText: '搜索或输入网址',
                isDense: true,
                filled: true,
                fillColor: inputFill,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide.none,
                ),
                prefixIcon: Icon(
                  _showingWebView && _currentUrl.startsWith('https://')
                      ? Icons.lock_outline
                      : Icons.search,
                  size: 18,
                  color: iconColor,
                ),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  onPressed: () => _handleInputSubmit(_addressController.text),
                ),
              ),
            ),
          ),
          if (_showingWebView)
            IconButton(
              icon: const Icon(Icons.refresh, size: 22),
              onPressed: () => _webViewController?.reload(),
            ),
        ],
      ),
    );
  }

  Widget _buildStartPage(ThemeData theme, bool isNight) {
    final cardBg = isNight ? const Color(0xFF1A1F29) : Colors.white;
    final cardBorder = isNight ? Colors.white12 : Colors.grey.shade200;
    final searchBorder = isNight ? Colors.white12 : Colors.grey.shade300;
    final subtleText = isNight ? Colors.white54 : Colors.grey.shade500;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GestureDetector(
                key: const Key('browser_brand_logo'),
                onLongPress: _openPinModal,
                child: Column(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: theme.colorScheme.primary
                                .withValues(alpha: 0.25),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.asset(
                          'assets/images/x_browser_icon.png',
                          width: 76,
                          height: 76,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'X Browser',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              TextField(
                controller: _homeSearchController,
                textInputAction: TextInputAction.search,
                onSubmitted: _handleInputSubmit,
                decoration: InputDecoration(
                  hintText: '全网极速搜索...',
                  filled: true,
                  fillColor: cardBg,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward),
                    onPressed: () =>
                        _handleInputSubmit(_homeSearchController.text),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide(color: searchBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide(color: searchBorder),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _bookmarks.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                  childAspectRatio: 1.05,
                ),
                itemBuilder: (context, index) {
                  final item = _bookmarks[index];
                  return InkWell(
                    onTap: () => _navigateTo(item.url),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: cardBorder),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircleAvatar(
                            backgroundColor:
                                item.color.withValues(alpha: isNight ? 0.22 : 0.12),
                            foregroundColor: item.color,
                            child: item.monogram != null
                                ? Text(
                                    item.monogram!,
                                    style: TextStyle(
                                      color: item.color,
                                      fontSize:
                                          item.monogram!.length > 1 ? 15 : 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  )
                                : Icon(item.icon),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            item.title,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 28),
              Text(
                '轻快 · 无痕 · 纯净浏览体验',
                style: TextStyle(color: subtleText, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar(ThemeData theme, bool isNight) {
    final barBg = isNight ? const Color(0xFF181C24) : Colors.white;
    final borderColor = isNight ? Colors.white12 : Colors.grey.shade200;

    return Container(
      height: 50,
      decoration: BoxDecoration(
        color: barBg,
        border: Border(top: BorderSide(color: borderColor)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          IconButton(
            onPressed: (_showingWebView || _canGoBack) ? _goBack : null,
            icon: const Icon(Icons.arrow_back_ios_new, size: 19),
            tooltip: '后退',
          ),
          IconButton(
            onPressed: (_showingWebView && _canGoForward) ? _goForward : null,
            icon: const Icon(Icons.arrow_forward_ios, size: 19),
            tooltip: '前进',
          ),
          GestureDetector(
            onLongPress: _openPinModal,
            child: IconButton(
              onPressed: _goHome,
              icon: const Icon(Icons.home_outlined, size: 24),
              tooltip: '主页',
            ),
          ),
          IconButton(
            onPressed: _showingWebView
                ? () => _webViewController?.reload()
                : () => _navigateTo('https://cn.bing.com'),
            icon: const Icon(Icons.explore_outlined, size: 22),
            tooltip: '发现',
          ),
        ],
      ),
    );
  }
}
