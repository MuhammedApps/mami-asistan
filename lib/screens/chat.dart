import 'dart:io';


import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mami_core/mami_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../services/capture.dart';
import '../theme.dart';
import '../widgets/markdown.dart';
import '../widgets/background.dart';
import '../widgets/key_link.dart';
import '../widgets/live_preview.dart';
import '../widgets/orb.dart';
import '../widgets/portrait.dart';

/// Ana ekran: küre, durum, düğmeler ve sohbet.
class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key, required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final messages = app.controller.current?.messages ?? const <ChatMessage>[];
    return StarBackground(
      child: LayoutBuilder(builder: (context, box) {
        final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
        final tight = box.maxHeight < 420 || keyboardOpen;
        // Küreye dokunmak mikrofonu açar, tekrar dokunmak kaydı bitirir.
        final globe = GestureDetector(
            key: const Key('kure'),
            behavior: HitTestBehavior.opaque,
            onTap: app.toggleMic,
            child: Orb(
                state: app.controller.state, level: app.settings.animation));
        final portrait = app.settings.portrait;
        final preview = app.live &&
            app.view == LiveView.camera &&
            Platform.isAndroid;
        final orb = portrait.isEmpty && !preview
            ? globe
            : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (portrait.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 190),
                      child: Portrait(
                          key: ValueKey(portrait),
                          load: () => app.captures.read(portrait),
                          state: app.controller.state),
                    ),
                  ),
                Expanded(child: globe),
                if (preview)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: LivePreview(app.camera),
                  ),
              ]);
        final showInput =
            !compact || app.showInput || messages.isNotEmpty || app.pending != null;
        return Column(children: [
          if (compact && !tight && app.placeWeather.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('${trTime(DateTime.now())} · ${app.placeWeather}',
                  style: TextStyle(fontSize: 13, color: MamiColors.muted)),
            ),
          if (app.controller.warning != null) const _Warning(),
          if (app.hasKey == false && !keyboardOpen) const _KeyHint(),
          if (messages.isEmpty) ...[
            if (!tight) ...[
              const SizedBox(height: 18),
              Text(
                  app.controller.userName.isEmpty
                      ? 'Merhaba 👋'
                      : 'Merhaba, ${app.controller.userName} 👋',
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              const Text('Size nasıl yardımcı olabilirim?'),
              const SizedBox(height: 8),
            ],
            Expanded(child: orb),
          ] else ...[
            if (!tight) SizedBox(height: compact ? 130 : 180, child: orb),
            Expanded(child: _Messages(messages)),
          ],
          const SizedBox(height: 6),
          const _StatusPill(),
          if (app.partial.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
              child: Text(app.partial,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: MamiColors.muted)),
            ),
          const SizedBox(height: 10),
          const _Modes(),
          const SizedBox(height: 8),
          const ControlButtons(),
          const SizedBox(height: 10),
          if (showInput) const InputBar(),
          const SizedBox(height: 10),
        ]);
      }),
    );
  }
}

/// Anahtar girilmemişken gösterilir.
class _KeyHint extends StatelessWidget {
  const _KeyHint();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              const ApiKeyLink(),
              OutlinedButton(
                  onPressed: () => AppScope.of(context).go(Section.settings),
                  child: const Text('Anahtarı gir')),
            ]),
      );
}

class _Warning extends StatelessWidget {
  const _Warning();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Material(
      color: MamiColors.warning,
      child: ListTile(
        dense: true,
        leading: Icon(Icons.warning_amber, color: MamiColors.orange),
        title: Text(app.controller.warning!),
        trailing: IconButton(
            tooltip: 'Kapat',
            icon: const Icon(Icons.close),
            onPressed: () {
              app.controller.warning = null;
              app.refresh();
            }),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final state = app.controller.state;
    return ValueListenableBuilder<bool>(
      valueListenable: cameraActive,
      builder: (context, camera, _) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
            color: MamiColors.card,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
                color: app.micActive || camera
                    ? MamiColors.red
                    : MamiColors.border)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (app.micActive || camera) ...[
            Icon(camera ? Icons.videocam : Icons.mic,
                size: 16, color: MamiColors.red),
            const SizedBox(width: 6),
          ],
          Text(camera ? 'Kamera açık' : stateLabel(state)),
          if (state == AssistantState.listening ||
              state == AssistantState.speaking) ...[
            const SizedBox(width: 10),
            const SizedBox(height: 18, child: Waveform()),
          ],
        ]),
      ),
    );
  }
}

class _Modes extends StatelessWidget {
  const _Modes();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    Widget chip(IconData icon, String label, bool on, ValueChanged<bool> set) =>
        FilterChip(
            avatar: Icon(icon, size: 16),
            label: Text(label),
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            selected: on,
            onSelected: set);
    return Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
      chip(Icons.graphic_eq, 'Canlı sohbet', app.live, app.setLive),
      chip(Icons.edit_note, 'Yazma', app.writing, app.setWriting),
      if (Platform.isLinux)
        chip(Icons.picture_in_picture_alt, 'Küçük pencere', app.mini,
            app.setMini),
      if (app.live) ...[
        chip(Icons.videocam_outlined, 'Görüntülü', app.view == LiveView.camera,
            (on) => app.setView(on ? LiveView.camera : LiveView.none)),
        chip(Icons.screen_share_outlined, 'Ekranım',
            app.view == LiveView.screen,
            (on) => app.setView(on ? LiveView.screen : LiveView.none)),
      ],
    ]);
  }
}

class ControlButtons extends StatelessWidget {
  const ControlButtons({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final busy = app.controller.state != AssistantState.idle;
    Widget round(IconData icon, String label, VoidCallback? onTap,
        {bool big = false, bool active = false, Color? color}) {
      final size = big ? 66.0 : 50.0;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Tooltip(
          message: label,
          child: Material(
            color: big
                ? (active ? const Color(0xFF8A1F2B) : const Color(0xFF0E5C8C))
                : MamiColors.card,
            shape: CircleBorder(
                side: BorderSide(
                    color: big ? MamiColors.cyan : MamiColors.border,
                    width: big ? 2 : 1)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                  width: size,
                  height: size,
                  child: Icon(icon,
                      size: big ? 32 : 23,
                      color: onTap == null
                          ? MamiColors.muted.withValues(alpha: 0.4)
                          : color ?? MamiColors.text,
                      semanticLabel: label)),
            ),
          ),
        ),
      );
    }

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        round(Icons.keyboard, 'Klavye', app.openKeyboard),
        round(app.micActive ? Icons.mic : Icons.mic_none,
            app.micActive ? 'Kaydı bitir' : 'Mikrofon', app.toggleMic,
            big: true, active: app.micActive),
        round(Icons.stop_rounded, 'Durdur', busy ? app.stopAll : null,
            color: MamiColors.red),
        round(Icons.photo_camera_outlined, 'Kamera', app.takePhoto),
        round(Icons.attach_file, 'Dosya ekle', app.attachFile),
      ]),
    );
  }
}

class InputBar extends StatefulWidget {
  const InputBar({super.key});

  @override
  State<InputBar> createState() => _InputBarState();
}

class _InputBarState extends State<InputBar> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    final app = AppScope.of(context);
    final value = _text.text;
    _text.clear();
    app.send(value);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (app.pending != null)
            Align(
              alignment: Alignment.centerLeft,
              child: InputChip(
                avatar: app.pending!.mime.startsWith('image/')
                    ? FutureBuilder<List<int>>(
                        future: app.captures.read(app.pending!.path),
                        builder: (_, shot) => CircleAvatar(
                            backgroundImage: shot.data == null
                                ? null
                                : MemoryImage(Uint8List.fromList(shot.data!))))
                    : const Icon(Icons.description, size: 18),
                label: Text(app.pending!.name, overflow: TextOverflow.ellipsis),
                onDeleted: () {
                  app.pending = null;
                  app.refresh();
                },
              ),
            ),
          TextField(
            controller: _text,
            focusNode: app.inputFocus,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            minLines: 1,
            maxLines: 4,
            keyboardType: TextInputType.text,
            decoration: InputDecoration(
              hintText: 'Bir mesaj yazın veya konuşun…',
              suffixIcon: IconButton(
                  tooltip: 'Gönder',
                  onPressed: _send,
                  icon: Icon(Icons.send, color: MamiColors.cyan)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Messages extends StatelessWidget {
  const _Messages(this.messages);
  final List<ChatMessage> messages;

  @override
  Widget build(BuildContext context) => ListView.builder(
        reverse: true,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        itemCount: messages.length,
        itemBuilder: (_, i) => MessageBubble(messages[messages.length - 1 - i]),
      );
}

class MessageBubble extends StatelessWidget {
  const MessageBubble(this.message, {super.key});
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final mine = message.role == Role.user;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: mine ? MamiColors.bubble : MamiColors.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: message.isError ? MamiColors.orange : MamiColors.border),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (message.attachment != null)
              Text('📎 ${message.attachment!.name}',
                  style: TextStyle(color: MamiColors.cyan, fontSize: 12)),
            if (mine)
              SelectableText(message.text)
            else
              MarkdownText(message.text),
            for (final s in message.sources)
              InkWell(
                onTap: () => launchUrl(Uri.parse(s.url),
                    mode: LaunchMode.externalApplication),
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('🔗 ${s.title}',
                      style: TextStyle(
                          color: MamiColors.cyan, fontSize: 12)),
                ),
              ),
            if (!mine && !message.isError)
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  tooltip: 'Kopyala',
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  icon: const Icon(Icons.copy),
                  onPressed: () async {
                    await copyToClipboard(message.text);
                    app.toast('Panoya kopyalandı.');
                  },
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

Future<void> copyToClipboard(String text) =>
    Clipboard.setData(ClipboardData(text: text));
