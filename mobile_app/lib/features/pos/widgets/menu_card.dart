import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/core/theme/pos_app_colors.dart';

import '../models/pos_models.dart';
import 'pos_shared.dart';

class MenuCard extends StatelessWidget {
  final PosMenuItem item;
  final VoidCallback onTap;

  const MenuCard({super.key, required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final available = item.isAvailable;
    final status = item.statusBadge ?? 'Tersedia';
    return Opacity(
      opacity: available ? 1 : .68,
      child: Material(
        color: PosAppColors.white,
        borderRadius: BorderRadius.circular(14),
        elevation: available ? 1 : 0,
        shadowColor: Colors.black26,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: available ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    height: 82,
                    width: double.infinity,
                    child: LayoutBuilder(
                      builder: (context, img) {
                        final maxBadgeWidth = img.maxWidth > 12
                            ? img.maxWidth - 12
                            : 0.0;
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            ColorFiltered(
                              colorFilter: available
                                  ? const ColorFilter.mode(
                                      Colors.transparent,
                                      BlendMode.dst,
                                    )
                                  : const ColorFilter.matrix([
                                      .2126,
                                      .7152,
                                      .0722,
                                      0,
                                      0,
                                      .2126,
                                      .7152,
                                      .0722,
                                      0,
                                      0,
                                      .2126,
                                      .7152,
                                      .0722,
                                      0,
                                      0,
                                      0,
                                      0,
                                      0,
                                      1,
                                      0,
                                    ]),
                              child:
                                  item.imageUrl == null ||
                                      item.imageUrl!.isEmpty
                                  ? _thumbnailFallback(item)
                                  : Image.network(
                                      item.imageUrl!,
                                      fit: BoxFit.cover,
                                      errorBuilder: (
                                        context,
                                        error,
                                        stackTrace,
                                      ) => _thumbnailFallback(item),
                                    ),
                            ),
                            Positioned(
                              top: 6,
                              left: 6,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: maxBadgeWidth,
                                ),
                                child: posPill(
                                  available ? status : 'HABIS TERJUAL',
                                  bg: available
                                      ? (status == 'Tersedia'
                                            ? PosAppColors.tertiary
                                            : PosAppColors.primary)
                                      : PosAppColors.error,
                                  fg: Colors.white,
                                  small: true,
                                ),
                              ),
                            ),
                            if (item.portionLabel != null)
                              Positioned(
                                right: 6,
                                bottom: 6,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: maxBadgeWidth,
                                  ),
                                  child: posPill(
                                    item.portionLabel!,
                                    bg: PosAppColors.white.withValues(
                                      alpha: .94,
                                    ),
                                    fg: PosAppColors.onSurface,
                                    small: true,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    color: available
                        ? PosAppColors.onSurface
                        : PosAppColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: PosAppColors.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          rp(item.basePrice),
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: available
                                ? PosAppColors.primary
                                : PosAppColors.outline,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: available
                            ? PosAppColors.primary
                            : PosAppColors.surfaceHighest,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        available ? Icons.add : Icons.block,
                        size: 17,
                        color: available ? Colors.white : PosAppColors.outline,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _thumbnailFallback(PosMenuItem item) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [PosAppColors.secondaryContainer, PosAppColors.primaryFixed],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Icon(
          item.placeholderIcon,
          size: 36,
          color: PosAppColors.primary.withValues(alpha: .7),
        ),
      ),
    );
  }
}
