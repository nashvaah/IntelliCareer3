import 'package:material_ui/material_ui.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';

enum BannerTone { info, success, error, warning }

/// Reusable status banner for validation errors, success confirmations, and security notices.
class StatusBanner extends StatelessWidget {
  const StatusBanner({super.key, this.message, required this.tone, this.title});

  final String? message;
  final BannerTone tone;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final Color accent;
    final Color background;
    final IconData icon;

    switch (tone) {
      case BannerTone.success:
        accent = context.isDarkMode
            ? const Color(0xFF4ADE80)
            : AppColors.successGreen;
        background = accent.withValues(alpha: context.isDarkMode ? 0.14 : 0.08);
        icon = Icons.check_circle_outline_rounded;
      case BannerTone.error:
        accent = context.isDarkMode
            ? AppColors.darkErrorRed
            : AppColors.errorRed;
        background = accent.withValues(alpha: context.isDarkMode ? 0.14 : 0.08);
        icon = Icons.error_outline_rounded;
      case BannerTone.warning:
        accent = context.isDarkMode
            ? const Color(0xFFFBBF24)
            : AppColors.warningAmber;
        background = accent.withValues(alpha: context.isDarkMode ? 0.14 : 0.08);
        icon = Icons.shield_outlined;
      case BannerTone.info:
        accent = AppColors.brightCyanBlue;
        background = context.isDarkMode
            ? const Color(0xFF1A324D)
            : AppColors.softBlue.withValues(alpha: 0.45);
        icon = Icons.info_outline_rounded;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(
                    title!,
                    style: TextStyle(
                      color: accent == AppColors.brightCyanBlue
                          ? context.appTextPrimary
                          : accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                ],
                if (message != null) ...[
                  if (title != null) const SizedBox(height: 3),
                  Text(
                    message!,
                    style: TextStyle(
                      color: tone == BannerTone.info
                          ? context.appTextPrimary
                          : accent,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
