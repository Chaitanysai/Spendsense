import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/app_spacing.dart';

class ProfileAvatar extends StatelessWidget {
  final Uint8List? imageBytes;
  final String name;
  final double radius;

  const ProfileAvatar({
    super.key,
    required this.imageBytes,
    required this.name,
    this.radius = 20,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = imageBytes != null && imageBytes!.isNotEmpty;
    if (AppColors.isPastelPalette) {
      final dark = AppColors.isDark(context);
      final size = radius * 2;
      final bg = dark
          ? Color.alphaBlend(
              AppColors.brandBright.withValues(alpha: 0.22),
              AppColors.darkSurfaceElevated,
            )
          : (AppColors.palette.id == 'pastel'
              ? AppPastel.yellow
              : AppColors.palette.softTints.first);
      final fg = dark
          ? AppColors.resolveInk(AppColors.brandBright, bg)
          : AppPastel.inkOn(bg);
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.well),
          border: dark ? Border.all(color: AppColors.borderDark) : null,
          image: hasImage
              ? DecorationImage(
                  image: MemoryImage(imageBytes!),
                  fit: BoxFit.cover,
                )
              : null,
        ),
        alignment: Alignment.center,
        child: hasImage
            ? null
            : Text(
                _initials(name),
                style: TextStyle(
                  color: fg,
                  fontWeight: FontWeight.w800,
                  fontSize: radius * 0.85,
                ),
              ),
      );
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.brand,
      backgroundImage: hasImage ? MemoryImage(imageBytes!) : null,
      child: hasImage
          ? null
          : Text(
              _initials(name),
              style: TextStyle(
                color: AppColors.onBrand,
                fontWeight: FontWeight.w700,
                fontSize: radius * 0.8,
              ),
            ),
    );
  }

  String _initials(String name) {
    final parts =
        name.trim().split(' ').where((part) => part.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }
}
