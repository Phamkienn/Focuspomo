#!/usr/bin/env bash
# Fails when the app could talk to anything but https://api.notion.com.
#
# From Phase 3 the app has Internet access, for one reason: the Notion
# Schedule sync. All of it goes through lib/services/notion/notion_http.dart,
# which checks host, scheme, port, path, method and body before sending.
# This script makes sure nothing else in the code can open a connection:
#
#  1. No URL with a scheme in lib/ except https://api.notion.com.
#  2. No network API (HttpClient, sockets, WebSocket, http/dio packages,
#     WebView, url_launcher, dart:html) in lib/ outside notion_http.dart.
#  3. No network API in the Android, iOS or Windows native code.
#  4. No HTTP client, WebView, analytics, crash-report or ads package in
#     pubspec.lock, even as a dependency of a dependency.
set -euo pipefail
cd "$(dirname "$0")/.."

transport='lib/services/notion/notion_http.dart'
failed=0
fail() {
  echo "::error::$1" >&2
  shift
  printf '  %s\n' "$@" >&2
  failed=1
}

# 1. URLs. Text shown to the user may name a site without a scheme
#    (notion.so/profile/integrations); the app never opens it.
urls="$(grep -rnoE '[A-Za-z][A-Za-z0-9+.-]*://[^ '\''")]*' lib |
  grep -vE ':https://api\.notion\.com(/[^ ]*)?$' || true)"
[ -z "$urls" ] || fail 'URL other than https://api.notion.com in lib/:' "$urls"

# The transport must name exactly one host.
hosts="$(grep -oE "static const host = '[^']*'" "$transport" || true)"
[ "$hosts" = "static const host = 'api.notion.com'" ] ||
  fail "$transport must keep: static const host = 'api.notion.com'" "${hosts:-(missing)}"

# 2. Network APIs in Dart.
dart_net='\b(HttpClient|HttpServer|HttpRequest|(Raw|Secure)?(Server)?Socket|RawDatagramSocket|WebSocket|InternetAddress|NetworkInterface|ConnectionTask|SecurityContext)\b|package:(http|dio|web_socket_channel|webview_flutter[a-z_]*|flutter_inappwebview|url_launcher[a-z_]*|cronet_http|cupertino_http|grpc)/|dart:html|dart:js|package:web/|launchUrl'
found="$(grep -rnE "$dart_net" lib --include='*.dart' | grep -v "^$transport:" || true)"
[ -z "$found" ] || fail "Network API outside $transport:" "$found"

# 3. Network APIs in native code (Kotlin, Swift, C++).
native_net='java\.net\.|javax\.net\.|HttpURLConnection|okhttp|android\.webkit|WebView|URLSession|NSURLConnection|NSURLRequest|WKWebView|Network\.framework|import Network|CFNetwork|WinHttp|InternetOpen|InternetConnect|URLDownloadToFile|WSAStartup|winsock|\bsocket\(|curl_easy'
native_dirs=()
for d in android/app/src/main/kotlin android/app/src/main/java ios/Runner ios/PomoTimer windows/runner; do
  [ -d "$d" ] && native_dirs+=("$d")
done
found="$(grep -rnEi "$native_net" "${native_dirs[@]}" \
  --include='*.kt' --include='*.java' --include='*.swift' --include='*.m' \
  --include='*.mm' --include='*.h' --include='*.cpp' --include='*.cc' || true)"
[ -z "$found" ] || fail 'Network API in native code:' "$found"

# 4. Packages.
bad_pkgs='^(http|dio|http2|web_socket_channel|webview_flutter.*|flutter_inappwebview.*|url_launcher.*|cronet_http|cupertino_http|ok_http|grpc|firebase.*|cloud_firestore|sentry.*|.*analytics.*|.*crashlytics.*|amplitude.*|mixpanel.*|onesignal.*|appcenter.*|google_mobile_ads|.*_ads|posthog.*|datadog.*|bugsnag.*|newrelic.*)$'
pkgs="$(sed -n 's/^  \([a-z0-9_]*\):$/\1/p' pubspec.lock)"
found="$(printf '%s\n' "$pkgs" | grep -E "$bad_pkgs" || true)"
[ -z "$found" ] || fail 'Package not allowed in pubspec.lock:' "$found"

if [ "$failed" -ne 0 ]; then
  exit 1
fi
echo "OK: the only network path is $transport, to api.notion.com."
