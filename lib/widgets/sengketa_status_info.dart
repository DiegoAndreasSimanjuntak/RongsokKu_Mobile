import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../models/sengketa_model.dart';
import '../theme.dart';
import '../widgets.dart';

class SengketaStatusInfo extends StatelessWidget {
  final SengketaModel sengketa;
  final bool includeComplaint;

  const SengketaStatusInfo({
    super.key,
    required this.sengketa,
    this.includeComplaint = false,
  });

  @override
  Widget build(BuildContext context) {
    final resolved = sengketa.status != 'menunggu';
    final details = <String>[
      if (includeComplaint && sengketa.complaint.isNotEmpty)
        'Aduan: ${sengketa.complaint}',
      if (resolved && sengketa.resolution.isNotEmpty)
        'Keputusan admin: ${sengketa.resolution}.',
      if (resolved)
        sengketa.penalty
            ? 'Peringatan diberikan kepada pengepul.'
            : 'Tidak ada peringatan untuk pengepul.',
      if (!resolved) 'Aduan sedang menunggu keputusan admin.',
    ];

    return InfoBox(
      icon: resolved ? LucideIcons.circleCheck : LucideIcons.info,
      title: resolved
          ? 'Sengketa terkonfirmasi admin'
          : 'Sengketa menunggu admin',
      text: details.join('\n'),
      bg: resolved ? AppColors.merk50 : AppColors.nilai50,
      fg: resolved ? AppColors.merk700 : AppColors.nilai700,
    );
  }
}
