import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../avatar/presentation/avatar_view.dart';
import '../../domain/post.dart';

/// The pictures of the artists who show their name on a post, next to those
/// names. Nothing for the others, not even a blank circle.
class CreditAvatars extends StatelessWidget {
  const CreditAvatars({super.key, required this.post, required this.size});

  final Post post;
  final double size;

  @override
  Widget build(BuildContext context) {
    final step = size * 0.75;
    final shown = [
      for (final credit in post.credits)
        if (credit.name != null) credit,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 6),
        child: SizedBox(
          width: size + step * (shown.length - 1),
          height: size,
          child: Stack(
            // Frames reach beyond the avatars.
            clipBehavior: Clip.none,
            children: [
              for (final (index, credit) in shown.indexed)
                PositionedDirectional(
                  start: step * index,
                  child: AvatarView(
                    avatar: credit.avatar,
                    color: credit.avatarColor,
                    name: credit.name!,
                    size: size,
                    frame: credit.frame,
                    border: Border.all(color: AppColors.surface),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
