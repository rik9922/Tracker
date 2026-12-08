import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/models/models.dart';
import '../config.dart';

class MediaHelper {
  MediaHelper._();

  static final ImagePicker _picker = ImagePicker();

  static Future<LocalAttachment?> capturePhoto({bool crop = false}) async {
    final picked = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
      maxWidth: 1800,
    );
    if (picked == null) return null;
    if (crop) {
      final cropped = await cropImage(picked.path, picked.name);
      if (cropped != null) return cropped;
    }
    return _fromXFile(picked);
  }

  static Future<LocalAttachment?> pickImageFromGallery({
    bool crop = false,
  }) async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1800,
    );
    if (picked == null) return null;
    if (crop) {
      final cropped = await cropImage(picked.path, picked.name);
      if (cropped != null) return cropped;
    }
    return _fromXFile(picked);
  }

  static Future<LocalAttachment?> pickReceiptDocument() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
    );
    final file = result?.files.firstOrNull;
    if (file == null || file.path == null) return null;
    final bytes = file.size;
    if (bytes > AppConfig.maxReceiptMb * 1024 * 1024) {
      throw Exception('Receipt must be under ${AppConfig.maxReceiptMb} MB.');
    }
    final ext = (file.extension ?? '').toLowerCase();
    final mime = ext == 'pdf'
        ? 'application/pdf'
        : ext == 'png'
            ? 'image/png'
            : ext == 'webp'
                ? 'image/webp'
                : 'image/jpeg';
    return LocalAttachment(
      path: file.path!,
      name: file.name,
      mimeType: mime,
      sizeBytes: bytes,
    );
  }

  static Future<LocalAttachment?> cropImage(
    String sourcePath,
    String fileName, {
    bool isSquare = false,
  }) async {
    final cropped = await ImageCropper().cropImage(
      sourcePath: sourcePath,
      aspectRatio: isSquare ? const CropAspectRatio(ratioX: 1, ratioY: 1) : null,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: isSquare ? 'Crop Avatar' : 'Crop Receipt',
          toolbarColor: const Color(0xFF0F766E),
          toolbarWidgetColor: Colors.white,
          activeControlsWidgetColor: const Color(0xFFF97316),
          initAspectRatio: CropAspectRatioPreset.original,
          lockAspectRatio: isSquare,
        ),
      ],
    );
    if (cropped == null) return null;
    final len = await File(cropped.path).length();
    return LocalAttachment(
      path: cropped.path,
      name: fileName,
      mimeType: 'image/jpeg',
      sizeBytes: len,
    );
  }

  static Future<LocalAttachment> _fromXFile(XFile file) async {
    final len = await File(file.path).length();
    final lower = file.name.toLowerCase();
    final mime = lower.endsWith('.png')
        ? 'image/png'
        : lower.endsWith('.webp')
            ? 'image/webp'
            : 'image/jpeg';
    return LocalAttachment(
      path: file.path,
      name: file.name,
      mimeType: mime,
      sizeBytes: len,
    );
  }
}
