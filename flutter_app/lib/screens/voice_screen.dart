// package:flutter/material.dart is deprecated in Flutter 3.50 in
// favour of package:material_ui, which does not exist in this SDK.
// Every screen in this app uses material.dart.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app.dart';
import '../l10n/strings.dart';
import '../providers/voice_provider.dart';
import '../services/voice/voice_service.dart';

String _stateLabel(VoiceState state) {
  switch (state) {
    case VoiceState.idle:
      return AppStrings.t('voiceIdle');
    case VoiceState.listening:
      return AppStrings.t('listening');
    case VoiceState.speaking:
      return AppStrings.t('speaking');
    case VoiceState.error:
      return AppStrings.t('voiceError');
  }
}

/// Voice input (speech-to-text) and output (text-to-speech), plus the
/// UI language switch (English / Bangla).
class VoiceScreen extends StatefulWidget {
  const VoiceScreen({super.key});

  @override
  State<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends State<VoiceScreen> {
  final _speakController = TextEditingController();

  @override
  void dispose() {
    _speakController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<VoiceProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('voiceTitle')),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.language),
            tooltip: AppStrings.t('language'),
            onSelected: (code) async {
              await LocaleSettings().save(code);
              if (context.mounted) setState(() {});
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'en',
                child: Text(AppStrings.t('english')),
              ),
              PopupMenuItem(
                value: 'bn',
                child: Text(AppStrings.t('bangla')),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (provider.loading)
            const Center(child: CircularProgressIndicator())
          else if (!provider.available)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(AppStrings.t('notAvailable')),
              ),
            )
          else ...[
            _buildStateCard(provider),
            const SizedBox(height: 16),
            _buildListenSection(provider),
            const SizedBox(height: 16),
            _buildTranscriptCard(provider),
            const SizedBox(height: 24),
            _buildSpeakSection(provider),
            const SizedBox(height: 24),
            _buildSettingsSection(provider),
          ],
        ],
      ),
    );
  }

  Widget _buildStateCard(VoiceProvider provider) {
    final color = provider.state == VoiceState.error
        ? AppColors.statusRed
        : provider.state == VoiceState.idle
            ? AppColors.statusGrey
            : AppColors.statusGreen;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.circle, size: 12, color: color),
            const SizedBox(width: 12),
            Expanded(child: Text(_stateLabel(provider.state))),
            if (provider.errorMessage != null)
              Expanded(
                child: Text(
                  provider.errorMessage!,
                  style: const TextStyle(color: AppColors.statusRed),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildListenSection(VoiceProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: IconButton(
            iconSize: 72,
            icon: Icon(
              provider.isListening ? Icons.mic : Icons.mic_none_outlined,
              color: provider.isListening
                  ? AppColors.accent
                  : AppColors.mutedText,
            ),
            onPressed: provider.isListening
                ? provider.stopListening
                : provider.startListening,
            tooltip: AppStrings.t(
              provider.isListening ? 'stopListening' : 'tapToListen',
            ),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            provider.isListening
                ? AppStrings.t('listening')
                : AppStrings.t('tapToListen'),
            style: const TextStyle(color: AppColors.mutedText),
          ),
        ),
      ],
    );
  }

  Widget _buildTranscriptCard(VoiceProvider provider) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  AppStrings.t('transcript'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                TextButton(
                  onPressed: provider.clearTranscript,
                  child: Text(AppStrings.t('clear')),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              provider.transcript.isEmpty
                  ? AppStrings.t('saySomething')
                  : provider.transcript,
              style: const TextStyle(color: AppColors.mutedText),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpeakSection(VoiceProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          AppStrings.t('textToSpeak'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _speakController,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: AppStrings.t('speakHint'),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: provider.isSpeaking
              ? provider.stopSpeaking
              : () => provider.speak(_speakController.text),
          icon: Icon(provider.isSpeaking ? Icons.stop : Icons.volume_up),
          label: Text(
            AppStrings.t(provider.isSpeaking ? 'stopSpeaking' : 'speak'),
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsSection(VoiceProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppStrings.t('voiceLanguage'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'en-US', label: Text('English (US)')),
            ButtonSegment(value: 'bn-BD', label: Text('বাংলা (BD)')),
          ],
          selected: {provider.localeId},
          onSelectionChanged: (selected) =>
              provider.setLocale(selected.first),
        ),
        const SizedBox(height: 16),
        Text(
          '${AppStrings.t('speechRate')}: '
          '${provider.speechRate.toStringAsFixed(2)}',
        ),
        Slider(
          value: provider.speechRate,
          min: 0,
          max: 1,
          divisions: 10,
          onChanged: provider.setSpeechRate,
        ),
        Text(
          '${AppStrings.t('speechPitch')}: '
          '${provider.pitch.toStringAsFixed(2)}',
        ),
        Slider(
          value: provider.pitch,
          min: 0.5,
          max: 2,
          divisions: 15,
          onChanged: provider.setPitch,
        ),
      ],
    );
  }
}
