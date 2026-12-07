import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const kPink = Color(0xFFFF4D6D);
const kOrange = Color(0xFFFF8A4C);
const kModel = 'claude-sonnet-5-5';

// ---------- AI call ----------
Future<String> askCoach(String key, String vibe, String mode, String text) async {
  final task = {
    'Openers': 'Their profile/bio:\n$text\n\nWrite 3 personalized opening messages referencing specific details.',
    'Reply': 'Their message / chat:\n$text\n\nWrite 3 reply options in different flavors.',
    'Rewrite': 'My draft message:\n$text\n\nRewrite it 3 ways: sharper, funnier, more confident.',
    'Agents': 'User asks their dating coach:\n$text\n\nGive 3 short, concrete suggestions or lines they can use.',
  }[mode]!;
  final system = 'You are Spark, a charismatic, witty dating coach. User style: $vibe. '
      'Platform: dating apps. Each option must be under 30 words, natural, respectful, never creepy, '
      'pushy or manipulative. Output ONLY the 3 options separated by a line containing exactly ---';
  try {
    final r = await http.post(
      Uri.parse('https://api.anthropic.com/v1/messages'),
      headers: {
        'content-type': 'application/json',
        'x-api-key': key,
        'anthropic-version': '2023-06-01',
      },
      body: jsonEncode({
        'model': kModel,
        'max_tokens': 600,
        'system': system,
        'messages': [
          {'role': 'user', 'content': task}
        ],
      }),
    );
    final d = jsonDecode(utf8.decode(r.bodyBytes));
    if (r.statusCode != 200) return 'ERR: ${d['error']?['message'] ?? r.statusCode}';
    return d['content'][0]['text'] as String;
  } catch (e) {
    return 'ERR: $e';
  }
}

// ---------- App entry ----------
void main() => runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: HomePage()));

// ---------- Overlay entry (floating bubble) ----------
@pragma('vm:entry-point')
void overlayMain() => runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: BubbleUI()));

// ---------- Main settings screen ----------
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final keyCtrl = TextEditingController();
  final vibes = ['Flirty', 'Funny', 'Confident', 'Playful', 'Smooth'];
  final picked = <String>{'Flirty', 'Funny', 'Confident'};
  String status = '';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      keyCtrl.text = p.getString('key') ?? '';
      final v = p.getStringList('vibes');
      if (v != null) setState(() => picked..clear()..addAll(v));
    });
  }

  Future<void> start() async {
    if (keyCtrl.text.trim().isEmpty) return setState(() => status = 'Pehle API key daalo.');
    final p = await SharedPreferences.getInstance();
    await p.setString('key', keyCtrl.text.trim());
    await p.setStringList('vibes', picked.toList());
    if (!await FlutterOverlayWindow.isPermissionGranted()) {
      await FlutterOverlayWindow.requestPermission();
      return setState(() => status = 'Permission allow karke wapas aao, phir Start dabao.');
    }
    if (await FlutterOverlayWindow.isActive()) await FlutterOverlayWindow.closeOverlay();
    await FlutterOverlayWindow.showOverlay(
      height: 150,
      width: 150,
      enableDrag: true,
      alignment: OverlayAlignment.centerRight,
      flag: OverlayFlag.focusPointer,
      overlayTitle: 'Spark',
      overlayContent: 'Dating coach active',
      visibility: NotificationVisibility.visibilityPublic,
    );
    await Future.delayed(const Duration(milliseconds: 800));
    await FlutterOverlayWindow.shareData({'key': keyCtrl.text.trim(), 'vibe': picked.join(' + ')});
    setState(() => status = 'Bubble chalu! Ab Tinder/Hinge/Snapchat kholo 🔥');
  }

  Future<void> stop() async {
    await FlutterOverlayWindow.closeOverlay();
    setState(() => status = 'Bubble band.');
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Spark 🔥 Dating Coach')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Anthropic API key', style: TextStyle(fontWeight: FontWeight.w600)),
          TextField(controller: keyCtrl, obscureText: true, decoration: const InputDecoration(hintText: 'sk-ant-...')),
          const SizedBox(height: 16),
          const Text('Mera style', style: TextStyle(fontWeight: FontWeight.w600)),
          Wrap(spacing: 8, children: [
            for (final v in vibes)
              FilterChip(
                label: Text(v),
                selected: picked.contains(v),
                onSelected: (s) => setState(() {
                  if (s) {
                    picked.add(v);
                  } else if (picked.length > 1) {
                    picked.remove(v);
                  }
                }),
              )
          ]),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kPink, padding: const EdgeInsets.all(14)),
            onPressed: start,
            child: const Text('Start floating bubble'),
          ),
          TextButton(onPressed: stop, child: const Text('Stop bubble')),
          Text(status),
        ]),
      );
}

// ---------- Floating bubble + panel ----------
class BubbleUI extends StatefulWidget {
  const BubbleUI({super.key});
  @override
  State<BubbleUI> createState() => _BubbleUIState();
}

class _BubbleUIState extends State<BubbleUI> {
  String key = '', vibe = 'Flirty + Funny + Confident';
  bool open = false, loading = false;
  String mode = 'Reply';
  final input = TextEditingController();
  List<String> results = [];
  String error = '';
  final modes = const {'Openers': Icons.bolt, 'Reply': Icons.chat_bubble, 'Rewrite': Icons.edit, 'Agents': Icons.forum};

  @override
  void initState() {
    super.initState();
    FlutterOverlayWindow.overlayListener.listen((d) {
      if (d is Map) setState(() {
        key = d['key'] ?? key;
        vibe = d['vibe'] ?? vibe;
      });
    });
  }

  Future<void> toggle(bool v) async {
    setState(() => open = v);
    if (v) {
      await FlutterOverlayWindow.resizeOverlay(340, 560, true);
    } else {
      await FlutterOverlayWindow.resizeOverlay(150, 150, true);
    }
  }

  Future<void> paste() async {
    final d = await Clipboard.getData('text/plain');
    if (d?.text != null) setState(() => input.text = d!.text!);
  }

  Future<void> run() async {
    if (input.text.trim().isEmpty) return;
    setState(() {
      loading = true;
      error = '';
      results = [];
    });
    final out = await askCoach(key, vibe, mode, input.text);
    setState(() {
      loading = false;
      if (out.startsWith('ERR:')) {
        error = out;
      } else {
        results = out.split(RegExp(r'\n\s*---\s*\n')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!open) {
      return Center(
        child: GestureDetector(
          onTap: () => toggle(true),
          child: Container(
            width: 80,
            height: 80,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [kPink, kOrange]),
              boxShadow: [BoxShadow(blurRadius: 10, color: Colors.black38)],
            ),
            child: const Center(child: Text('🔥', style: TextStyle(fontSize: 34))),
          ),
        ),
      );
    }
    return Material(
      color: Colors.transparent,
      child: Container(
        margin: const EdgeInsets.all(4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF17101A),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: kPink, width: 1.5),
        ),
        child: Column(children: [
          Row(children: [
            const Text('Spark 🔥', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            const Spacer(),
            IconButton(onPressed: () => toggle(false), icon: const Icon(Icons.close, color: Colors.white)),
          ]),
          Wrap(spacing: 6, children: [
            for (final e in modes.entries)
              ChoiceChip(
                avatar: Icon(e.value, size: 16, color: mode == e.key ? Colors.white : kPink),
                label: Text(e.key),
                selected: mode == e.key,
                selectedColor: kPink,
                labelStyle: TextStyle(color: mode == e.key ? Colors.white : Colors.black),
                onSelected: (_) => setState(() => mode = e.key),
              )
          ]),
          const SizedBox(height: 8),
          TextField(
            controller: input,
            maxLines: 3,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: mode == 'Openers'
                  ? 'Unki bio / profile details'
                  : mode == 'Rewrite'
                      ? 'Apna draft message'
                      : mode == 'Agents'
                          ? 'Coach se kuch bhi pucho'
                          : 'Unka message paste karo',
              hintStyle: const TextStyle(color: Colors.white54),
              filled: true,
              fillColor: Colors.white10,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          Row(children: [
            TextButton.icon(onPressed: paste, icon: const Icon(Icons.paste, size: 16), label: const Text('Paste')),
            const Spacer(),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: kPink),
              onPressed: loading ? null : run,
              child: Text(loading ? 'Thinking…' : 'Generate'),
            ),
          ]),
          Expanded(
            child: ListView(children: [
              if (error.isNotEmpty) Text(error, style: const TextStyle(color: kOrange)),
              for (final r in results)
                Card(
                  color: Colors.white10,
                  child: ListTile(
                    title: Text(r, style: const TextStyle(color: Colors.white)),
                    trailing: IconButton(
                      icon: const Icon(Icons.copy, color: kPink),
                      onPressed: () => Clipboard.setData(ClipboardData(text: r)),
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
