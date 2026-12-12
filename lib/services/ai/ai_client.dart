import 'dart:async';
import 'dart:convert';
import 'dart:io';

enum AiKind { openai, anthropic, gemini, ollama }

/// What the app understood from the API URL.
class AiProvider {
  final String name;
  final AiKind kind;
  final String defaultModel; // may be empty when it can not be guessed
  final Uri _base;
  const AiProvider(this.name, this.kind, this.defaultModel, this._base);

  /// The URL the request is sent to.
  Uri endpointFor(String model) {
    final path = _base.path;
    final origin = '${_base.scheme}://${_base.host}${_base.hasPort ? ':${_base.port}' : ''}';
    switch (kind) {
      case AiKind.anthropic:
        return path.contains('/messages') ? _base : Uri.parse('$origin/v1/messages');
      case AiKind.gemini:
        return path.toLowerCase().contains(':generatecontent')
            ? _base
            : Uri.parse('$origin/v1beta/models/$model:generateContent');
      case AiKind.ollama:
        return path.contains('/api/') ? _base : Uri.parse('$origin/api/chat');
      case AiKind.openai:
        if (path.contains('chat/completions')) return _base;
        if (path.isEmpty || path == '/' || path == '/v1' || path == '/v1/') {
          return Uri.parse('$origin/v1/chat/completions');
        }
        return Uri.parse('${_base.toString().replaceAll(RegExp(r'/+$'), '')}/chat/completions');
    }
  }
}

class AiException implements Exception {
  final String message;
  AiException(this.message);
  @override
  String toString() => message;
}

const _openAiLike = <String, List<String>>{
  // host fragment: [display name, default model ('' = the user must type it)]
  'api.openai.com': ['OpenAI', 'gpt-4o-mini'],
  'api.groq.com': ['Groq', 'llama-3.3-70b-versatile'],
  'openrouter.ai': ['OpenRouter', 'openai/gpt-4o-mini'],
  'api.deepseek.com': ['DeepSeek', 'deepseek-chat'],
  'api.mistral.ai': ['Mistral', 'mistral-small-latest'],
  'api.together.xyz': ['Together AI', ''],
  'api.x.ai': ['xAI', ''],
  'api.perplexity.ai': ['Perplexity', ''],
  'api.fireworks.ai': ['Fireworks', ''],
  'api.cerebras.ai': ['Cerebras', ''],
};

/// Recognises the provider (and so the request format) from the API URL.
AiProvider? detectProvider(String raw) {
  var url = raw.trim();
  if (url.isEmpty) return null;
  if (!url.contains('://')) url = 'https://$url';
  final u = Uri.tryParse(url);
  if (u == null || u.host.isEmpty) return null;
  final host = u.host.toLowerCase();
  final path = u.path.toLowerCase();

  if (host.endsWith('anthropic.com')) {
    return AiProvider('Anthropic (Claude)', AiKind.anthropic, 'claude-sonnet-5-5', u);
  }
  if (host.endsWith('googleapis.com') || host.contains('generativelanguage') || path.contains(':generatecontent')) {
    return AiProvider('Google (Gemini)', AiKind.gemini, 'gemini-2.0-flash', u);
  }
  if (u.port == 11434 || path.contains('/api/chat') || path.contains('/api/generate')) {
    return AiProvider('Ollama (${u.host})', AiKind.ollama, 'llama3.2', u);
  }
  for (final e in _openAiLike.entries) {
    if (host == e.key || host.endsWith('.${e.key}')) {
      return AiProvider(e.value[0], AiKind.openai, e.value[1], u);
    }
  }
  return AiProvider('OpenAI-compatible (${u.host})', AiKind.openai, '', u);
}

String _httpError(int code, String body) {
  String detail = '';
  try {
    final j = jsonDecode(body);
    final e = j is Map ? (j['error'] ?? j['message']) : null;
    detail = e is Map ? (e['message'] ?? '').toString() : (e ?? '').toString();
  } catch (_) {}
  if (detail.isEmpty) detail = body.length > 200 ? body.substring(0, 200) : body;
  switch (code) {
    case 401:
    case 403:
      return 'The API key was rejected (HTTP $code). $detail'.trim();
    case 404:
      return 'Wrong URL or model name (HTTP 404). $detail'.trim();
    case 429:
      return 'Rate limit or quota reached (HTTP 429). $detail'.trim();
    default:
      return 'The service answered with HTTP $code. $detail'.trim();
  }
}

/// Sends [prompt] to the configured service and returns the text of the answer.
Future<String> askAi({
  required String url,
  required String key,
  required String model,
  required String system,
  required String prompt,
}) async {
  final p = detectProvider(url);
  if (p == null) throw AiException('Enter a valid API URL in Settings.');
  final m = model.trim().isEmpty ? p.defaultModel : model.trim();
  if (m.isEmpty) {
    throw AiException('Enter the model name in Settings (it can not be guessed from this URL).');
  }
  final uri = p.endpointFor(m);
  final k = key.trim();

  final headers = <String, String>{'content-type': 'application/json; charset=utf-8'};
  Object body;
  switch (p.kind) {
    case AiKind.anthropic:
      if (k.isNotEmpty) headers['x-api-key'] = k;
      headers['anthropic-version'] = '2023-06-01';
      body = {
        'model': m,
        'max_tokens': 1000,
        'system': system,
        'messages': [
          {'role': 'user', 'content': prompt}
        ],
      };
      break;
    case AiKind.gemini:
      if (k.isNotEmpty) headers['x-goog-api-key'] = k;
      body = {
        'systemInstruction': {
          'parts': [
            {'text': system}
          ]
        },
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': prompt}
            ]
          }
        ],
      };
      break;
    case AiKind.ollama:
      if (k.isNotEmpty) headers['authorization'] = 'Bearer $k';
      body = uri.path.contains('/api/generate')
          ? {'model': m, 'system': system, 'prompt': prompt, 'stream': false}
          : {
              'model': m,
              'stream': false,
              'messages': [
                {'role': 'system', 'content': system},
                {'role': 'user', 'content': prompt}
              ],
            };
      break;
    case AiKind.openai:
      if (k.isNotEmpty) headers['authorization'] = 'Bearer $k';
      body = {
        'model': m,
        'messages': [
          {'role': 'system', 'content': system},
          {'role': 'user', 'content': prompt}
        ],
      };
      break;
  }

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final req = await client.postUrl(uri).timeout(const Duration(seconds: 25));
    headers.forEach((name, value) => req.headers.set(name, value));
    req.add(utf8.encode(jsonEncode(body)));
    final resp = await req.close().timeout(const Duration(seconds: 90));
    final text = await resp.transform(utf8.decoder).join();
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw AiException(_httpError(resp.statusCode, text));
    }
    final out = _extract(p.kind, text).trim();
    if (out.isEmpty) throw AiException('The service returned an empty answer.');
    return out;
  } on AiException {
    rethrow;
  } on SocketException {
    throw AiException('No internet connection, or the server can not be reached.');
  } on HandshakeException {
    throw AiException('Secure connection failed. Check the URL (https) and the phone date and time.');
  } on TimeoutException {
    throw AiException('The AI service took too long to answer.');
  } catch (e) {
    throw AiException('Request failed: $e');
  } finally {
    client.close(force: true);
  }
}

String _extract(AiKind kind, String text) {
  try {
    final j = jsonDecode(text);
    switch (kind) {
      case AiKind.openai:
        return (j['choices'][0]['message']['content'] ?? '').toString();
      case AiKind.anthropic:
        return (j['content'] as List)
            .where((b) => b is Map && b['type'] == 'text')
            .map((b) => b['text'])
            .join('\n');
      case AiKind.gemini:
        return (j['candidates'][0]['content']['parts'] as List).map((x) => x['text'] ?? '').join('\n');
      case AiKind.ollama:
        return ((j['message'] != null ? j['message']['content'] : j['response']) ?? '').toString();
    }
  } catch (_) {
    throw AiException('Unexpected answer format. Check that the URL matches the provider.');
  }
}
