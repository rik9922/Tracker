import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

String initials(String? name) {
  if (name == null || name.trim().isEmpty) return '?';
  final parts =
      name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) {
    return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
  }
  return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
}

String titleCase(String value) {
  return value.replaceAll('_', ' ').split(' ').map((word) {
    if (word.isEmpty) return word;
    return word[0].toUpperCase() + word.substring(1);
  }).join(' ');
}

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

Color parseHexColor(String? hex, {Color fallback = const Color(0xFF0F766E)}) {
  if (hex == null || hex.trim().isEmpty) return fallback;
  var clean = hex.trim().replaceFirst('#', '');
  if (clean.length == 6) {
    clean = 'FF$clean';
  }
  final parsed = int.tryParse(clean, radix: 16);
  return parsed != null ? Color(parsed) : fallback;
}

IconData categoryIconData(String? iconName) {
  return switch (iconName) {
    'utensils' => LucideIcons.utensils,
    'bed-double' => LucideIcons.bedDouble,
    'car' => LucideIcons.car,
    'ticket' => LucideIcons.ticket,
    'shopping-bag' => LucideIcons.shoppingBag,
    'shopping-cart' => LucideIcons.shoppingCart,
    'martini' => LucideIcons.martini,
    'ticket-check' => LucideIcons.ticketCheck,
    'heart-pulse' => LucideIcons.heartPulse,
    'hand-coins' => LucideIcons.handCoins,
    'plug' => LucideIcons.plug,
    'receipt' => LucideIcons.receipt,
    _ => LucideIcons.receipt,
  };
}
