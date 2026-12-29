import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';
import 'package:mangayomi/utils/constant.dart';

/// The full screen shown while the app finishes starting up.
class LoadingIcon extends StatelessWidget {
  const LoadingIcon({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.shiori.color.ink0,
      body: Center(
        child: Image.asset(
          appIconAssets[2],
          cacheWidth: 300,
          fit: BoxFit.cover,
          height: 100,
        ),
      ),
    );
  }
}
