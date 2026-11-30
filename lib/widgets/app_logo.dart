import 'package:flutter/material.dart';
import '../app/app_assets.dart';

/// Uses the supplied icon in compact spaces and the full logo on receipts.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 84, this.wordmark = false});
  final double size;
  final bool wordmark;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(wordmark ? 0 : size * .06),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(size * .2)),
        child: Image.asset(wordmark ? AppAssets.logo : AppAssets.icon,
            fit: BoxFit.contain, semanticLabel: 'AgriTrack Pro logo'),
      );
}
