import 'package:flutter/material.dart';

import '../services/database_service.dart';
import '../theme.dart';
import '../widgets.dart';

class PrivatePhotoCard extends StatelessWidget {
  final String kind;
  final int id;
  final String title;

  const PrivatePhotoCard({
    super.key,
    required this.kind,
    required this.id,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    final service = DatabaseService.instance;
    final imageUri = service.privateMediaUri(kind, id);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: T.bodyBold),
          const SizedBox(height: 10),
          InkWell(
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => Dialog(
                child: InteractiveViewer(
                  child: Image.network(
                    imageUri.toString(),
                    headers: service.privateMediaHeaders,
                    errorBuilder: (_, _, _) => const Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('Foto tidak dapat dimuat.'),
                    ),
                  ),
                ),
              ),
            ),
            borderRadius: BorderRadius.circular(12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                imageUri.toString(),
                headers: service.privateMediaHeaders,
                width: double.infinity,
                height: 170,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return const SizedBox(
                    height: 170,
                    child: Center(child: CircularProgressIndicator()),
                  );
                },
                errorBuilder: (_, _, _) => const SizedBox(
                  height: 170,
                  child: Center(child: Text('Foto tidak dapat dimuat.')),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
