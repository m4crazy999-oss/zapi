import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/chat_message.dart';

class PollBubbleContent extends StatelessWidget {
  const PollBubbleContent({
    super.key,
    required this.message,
    required this.currentUid,
    required this.isMine,
    required this.isDark,
    required this.textColor,
    required this.secondaryText,
    this.onVoteOption,
  });

  final ChatMessage message;
  final String currentUid;
  final bool isMine;
  final bool isDark;
  final Color textColor;
  final Color secondaryText;
  final ValueChanged<int>? onVoteOption;

  @override
  Widget build(BuildContext context) {
    final accentColor = Theme.of(context).colorScheme.primary;
    final totalVoters = message.totalPollVoters;
    final options = message.pollOptions;

    return SizedBox(
      width: 248,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.poll_rounded,
                size: 16,
                color: accentColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  message.pollAllowMultiple ? 'Enquete · múltipla' : 'Enquete',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            message.text,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: textColor,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < options.length; i++) ...[
            _PollOptionTile(
              label: options[i],
              votes: message.voteCountFor(i),
              totalVoters: totalVoters,
              selected: message.hasVotedOption(currentUid, i),
              isDark: isDark,
              accentColor: accentColor,
              textColor: textColor,
              secondaryText: secondaryText,
              onTap: onVoteOption == null ? null : () => onVoteOption!(i),
            ),
            if (i < options.length - 1) const SizedBox(height: 6),
          ],
          const SizedBox(height: 6),
          Text(
            totalVoters == 0
                ? 'Nenhum voto ainda — toque para votar'
                : totalVoters == 1
                    ? '1 pessoa votou'
                    : '$totalVoters pessoas votaram',
            style: TextStyle(
              fontSize: 11.5,
              color: secondaryText,
            ),
          ),
        ],
      ),
    );
  }
}

class _PollOptionTile extends StatelessWidget {
  const _PollOptionTile({
    required this.label,
    required this.votes,
    required this.totalVoters,
    required this.selected,
    required this.isDark,
    required this.accentColor,
    required this.textColor,
    required this.secondaryText,
    this.onTap,
  });

  final String label;
  final int votes;
  final int totalVoters;
  final bool selected;
  final bool isDark;
  final Color accentColor;
  final Color textColor;
  final Color secondaryText;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fraction = totalVoters == 0 ? 0.0 : (votes / totalVoters).clamp(0.0, 1.0);
    final percentLabel = totalVoters == 0 ? '' : '${(fraction * 100).round()}%';

    final borderColor = selected
        ? accentColor
        : (isDark
            ? Colors.white.withValues(alpha: 0.14)
            : Colors.black.withValues(alpha: 0.10));
    final trackBg = isDark
        ? Colors.black.withValues(alpha: 0.20)
        : Colors.white.withValues(alpha: 0.65);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            color: trackBg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: borderColor,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Stack(
              children: [
                Positioned.fill(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: fraction,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      color: accentColor.withValues(
                        alpha: selected
                            ? (isDark ? 0.34 : 0.22)
                            : (isDark ? 0.18 : 0.12),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 17,
                        color: selected ? accentColor : secondaryText,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: textColor,
                          ),
                        ),
                      ),
                      if (percentLabel.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          '$votes ($percentLabel)',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: selected ? accentColor : secondaryText,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
