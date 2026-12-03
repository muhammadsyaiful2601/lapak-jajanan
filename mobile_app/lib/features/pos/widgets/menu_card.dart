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
        borderRadius: BorderRadius.circular(16),
        elevation: available ? 1 : 0,
        shadowColor: Colors.black26,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: available ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    height: 118,
                    width: double.infinity,
                    child: Stack(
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
                          child: item.imageUrl == null || item.imageUrl!.isEmpty
                              ? _thumbnailFallback(item)
                              : Image.network(
                                  item.imageUrl!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) =>
                                      _thumbnailFallback(item),
                                ),
                        ),
                        Positioned(
                          top: 7,
                          left: 7,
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
                        if (item.portionLabel != null)
                          Positioned(
                            right: 7,
                            bottom: 7,
                            child: posPill(
                              item.portionLabel!,
                              bg: PosAppColors.white.withValues(alpha: .94),
                              fg: PosAppColors.onSurface,
                              small: true,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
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
                    fontSize: 11,
                    color: PosAppColors.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      rp(item.basePrice),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: available
                            ? PosAppColors.primary
                            : PosAppColors.outline,
                      ),
                    ),
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: available
                            ? PosAppColors.primary
                            : PosAppColors.surfaceHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        available ? Icons.add : Icons.block,
                        size: 20,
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
          size: 48,
          color: PosAppColors.primary.withValues(alpha: .7),
        ),
      ),
    );
  }
}
