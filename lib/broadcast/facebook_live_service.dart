import 'dart:convert';
import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// A Facebook profile or Page that can receive a live broadcast.
class FacebookLiveDestination {
  const FacebookLiveDestination({required this.id, required this.name, required this.isPage, required this.accessToken});
  final String id;
  final String name;
  final bool isPage;
  final String accessToken;
  @override
  String toString() => 'FacebookLiveDestination($name)';
}

class FacebookLiveSession {
  const FacebookLiveSession({required this.videoId, required this.serverUrl, required this.streamKey, required this.accessToken});
  final String videoId;
  final String serverUrl;
  final String streamKey;
  final String accessToken;
  @override
  String toString() => 'FacebookLiveSession($videoId)';
}

/// Facebook Login and Live Video Graph API integration. Secrets are never included in
/// exception messages or diagnostic strings.
class FacebookLiveService {
  FacebookLiveService._();
  static final FacebookLiveService instance = FacebookLiveService._();
  static const _secure = FlutterSecureStorage();
  static const _graph = 'https://graph.facebook.com/v27.0';
  static const _userTokenKey = 'facebook_user_access_token';
  static const _timeout = Duration(seconds: 20);

  Future<String?> get connectedAccount async => _secure.read(key: 'facebook_account_name');

  Future<String> connect() async {
    final result = await FacebookAuth.instance.login(permissions: const [
      'public_profile', 'pages_show_list', 'pages_read_engagement',
      'pages_manage_posts', 'publish_video',
    ]);
    if (result.status != LoginStatus.success || result.accessToken == null) {
      if (result.status == LoginStatus.cancelled) throw Exception('Facebook login was cancelled.');
      throw Exception(result.message?.trim().isNotEmpty == true ? result.message! : 'Facebook login failed. Check the app permissions and try again.');
    }
    final token = result.accessToken!.tokenString;
    final me = await _get('me', {'fields': 'id,name'}, token);
    final name = (me['name'] ?? 'Facebook account').toString();
    await _secure.write(key: _userTokenKey, value: token);
    await _secure.write(key: 'facebook_account_name', value: name);
    return name;
  }

  Future<void> disconnect() async {
    await _secure.delete(key: _userTokenKey);
    await _secure.delete(key: 'facebook_account_name');
    await FacebookAuth.instance.logOut();
  }

  Future<List<FacebookLiveDestination>> destinations({bool includeProfile = true}) async {
    final token = await _secure.read(key: _userTokenKey);
    if (token == null || token.isEmpty) throw Exception('Connect your Facebook account first.');
    final result = <FacebookLiveDestination>[];
    if (includeProfile) {
      try {
        final me = await _get('me', {'fields': 'id,name'}, token);
        final id = me['id']?.toString() ?? '';
        if (id.isNotEmpty) result.add(FacebookLiveDestination(id: 'me', name: 'My profile (${me['name'] ?? 'Facebook'})', isPage: false, accessToken: token));
      } catch (_) {
        // Pages can still be available when profile publishing is not enabled.
      }
    }
    Map<String, dynamic>? pages;
    try {
      pages = await _get('me/accounts', {'fields': 'id,name,access_token', 'limit': '100'}, token);
    } catch (_) {
      if (result.isEmpty) rethrow;
    }
    final data = pages?['data'];
    if (data is List) {
      for (final item in data.whereType<Map>()) {
        final id = item['id']?.toString() ?? '';
        final pageToken = item['access_token']?.toString() ?? '';
        if (id.isNotEmpty && pageToken.isNotEmpty) {
          result.add(FacebookLiveDestination(id: id, name: item['name']?.toString() ?? 'Facebook Page', isPage: true, accessToken: pageToken));
        }
      }
    }
    if (result.isEmpty) throw Exception('No eligible Facebook profile or Pages were returned. Check Pages access and publishing permissions.');
    return result;
  }

  Future<FacebookLiveSession> createLive({required FacebookLiveDestination destination, required String title, required String description, String privacy = 'EVERYONE'}) async {
    final fields = <String, String>{
      'status': 'LIVE_NOW',
      'title': title.trim().isEmpty ? 'Live cricket match' : (title.trim().length > 254 ? title.trim().substring(0, 254) : title.trim()),
      'description': description.trim(),
    };
    if (!destination.isPage) fields['privacy'] = jsonEncode({'value': privacy});
    final body = await _post('${destination.id}/live_videos', fields, destination.accessToken);
    final id = body['id']?.toString() ?? '';
    final ingest = body['secure_stream_url']?.toString() ?? '';
    final marker = ingest.indexOf('/rtmp/');
    if (id.isEmpty || marker < 0 || marker + 6 >= ingest.length) {
      throw Exception('Facebook did not return a secure stream address.');
    }
    final server = ingest.substring(0, marker + 5);
    final key = ingest.substring(marker + 6);
    if (!server.startsWith('rtmps://') || key.isEmpty) throw Exception('Facebook returned an invalid secure stream address.');
    return FacebookLiveSession(videoId: id, serverUrl: server, streamKey: key, accessToken: destination.accessToken);
  }

  Future<void> endLive(FacebookLiveSession session) async {
    await _post(session.videoId, {'end_live_video': 'true'}, session.accessToken);
  }

  Future<Map<String, dynamic>> _get(String path, Map<String, String> params, String token) async {
    final uri = Uri.parse('$_graph/$path').replace(queryParameters: {...params, 'access_token': token});
    final response = await http.get(uri).timeout(_timeout);
    return _decode(response);
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, String> fields, String token) async {
    final response = await http.post(Uri.parse('$_graph/$path'), body: {...fields, 'access_token': token}).timeout(_timeout);
    return _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    Map<String, dynamic> json;
    try { json = Map<String, dynamic>.from(jsonDecode(response.body) as Map); }
    catch (_) { throw Exception('Facebook returned an unreadable response.'); }
    final error = json['error'];
    if (response.statusCode < 200 || response.statusCode >= 300 || error is Map) {
      final code = error is Map ? error['error_subcode'] : null;
      final message = error is Map ? (error['error_user_msg'] ?? error['message'])?.toString() : null;
      if (code == 1363120) throw Exception('Facebook requires the account to be at least 60 days old before going live.');
      if (code == 1363144) throw Exception('Facebook requires at least 100 followers on this profile or Page before going live.');
      final apiCode = error is Map ? error['code'] : null;
      if (apiCode == 10 || apiCode == 200 || apiCode == 299) throw Exception('Facebook has not granted this app permission to publish live video. Check Meta App Review and tester access.');
      throw Exception(message?.isNotEmpty == true ? message! : 'Facebook request failed (${response.statusCode}).');
    }
    return json;
  }
}
