import 'dart:io';
import 'package:flutter/material.dart';

class ProofPhotoCard extends StatelessWidget {
  final List<File> imageFiles;
  final VoidCallback onPickImage;
  final VoidCallback onRemoveImage;

  const ProofPhotoCard({
    super.key,
    required this.imageFiles,
    required this.onPickImage,
    required this.onRemoveImage,
  });

  @override
  Widget build(BuildContext context) {
    if (imageFiles.isNotEmpty) {
      return Column(
        children: [
          Center(
            child: Stack(
              alignment: Alignment.topRight,
              children: [
                Container(
                  height: 160,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300),
                    image: DecorationImage(
                      image: FileImage(imageFiles.first),
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.cancel, color: Colors.red, size: 28),
                  onPressed: onRemoveImage,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      );
    }

    return Column(
      children: [
        OutlinedButton.icon(
          onPressed: onPickImage,
          icon: const Icon(Icons.camera_alt, color: Colors.grey),
          label: const Text(
            'ถ่ายรูปหลักฐาน (ถ้าต้องการ / ไม่บังคับ)',
            style: TextStyle(color: Colors.grey),
          ),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 45),
            side: BorderSide(color: Colors.grey.shade400),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
