import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

typedef CreatedPollDraft = ({
  String question,
  List<String> options,
  bool allowMultiple,
});

Future<CreatedPollDraft?> showChatPollSheet(BuildContext context) {
  return showModalBottomSheet<CreatedPollDraft>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _ChatPollSheet(),
  );
}

class _ChatPollSheet extends StatefulWidget {
  const _ChatPollSheet();

  @override
  State<_ChatPollSheet> createState() => _ChatPollSheetState();
}

class _ChatPollSheetState extends State<_ChatPollSheet> {
  final _questionController = TextEditingController();
  final List<TextEditingController> _optionControllers = [
    TextEditingController(),
    TextEditingController(),
  ];
  bool _allowMultiple = false;

  @override
  void dispose() {
    _questionController.dispose();
    for (final c in _optionControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _addOption() {
    if (_optionControllers.length >= 5) return;
    setState(() {
      _optionControllers.add(TextEditingController());
    });
  }

  void _removeOption(int index) {
    if (_optionControllers.length <= 2) return;
    setState(() {
      final removed = _optionControllers.removeAt(index);
      removed.dispose();
    });
  }

  bool get _canSubmit {
    if (_questionController.text.trim().isEmpty) return false;
    final nonEmpty =
        _optionControllers.where((c) => c.text.trim().isNotEmpty).length;
    return nonEmpty >= 2;
  }

  void _submit() {
    if (!_canSubmit) return;
    final options = _optionControllers
        .map((c) => c.text.trim())
        .where((text) => text.isNotEmpty)
        .toList();
    Navigator.pop<CreatedPollDraft>(context, (
      question: _questionController.text.trim(),
      options: options,
      allowMultiple: _allowMultiple,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.poll_rounded, color: AppColors.emerald),
                const SizedBox(width: 8),
                Text(
                  'Nova enquete',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _questionController,
              maxLength: 280,
              maxLines: 2,
              minLines: 1,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Pergunta',
                hintText: 'Ex.: Qual horário fica melhor hoje?',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Opções (${_optionControllers.length}/5)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _optionControllers.length; i++) ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _optionControllers[i],
                      maxLength: 100,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Opção ${i + 1}',
                        counterText: '',
                      ),
                    ),
                  ),
                  if (_optionControllers.length > 2) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Remover opção',
                      onPressed: () => _removeOption(i),
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
            ],
            if (_optionControllers.length < 5)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _addOption,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Adicionar opção'),
                ),
              ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _allowMultiple,
              title: const Text('Permitir múltiplas respostas'),
              onChanged: (v) => setState(() => _allowMultiple = v),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _canSubmit ? _submit : null,
              icon: const Icon(Icons.send_rounded),
              label: const Text('Enviar enquete'),
            ),
          ],
        ),
      ),
    );
  }
}
