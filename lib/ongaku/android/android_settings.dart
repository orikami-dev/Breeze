/*
 *     Ondéa — an Apple Music style edition of Musify.
 *     Based on Musify, Copyright (C) 2026 Valeri Gokadze.
 *
 *     This program is free software: you can redistribute it and/or modify
 *     it under the terms of the GNU General Public License as published by
 *     the Free Software Foundation, either version 3 of the License, or
 *     (at your option) any later version. See <https://www.gnu.org/licenses/>.
 */

import 'package:material_ui/material_ui.dart';
import 'package:musify/ongaku/android/android_bridge.dart';
import 'package:musify/ongaku/l10n/android_strings.dart';
import 'package:musify/ongaku/widgets/ongaku_settings_ui.dart';
import 'package:musify/utilities/platform_utils.dart';

/// Settings row "Reprendre la lecture au branchement" (Android only, empty
/// elsewhere). Integration point: put it in the Lecture group of the
/// settings.
Widget androidAutoSettingsEntry(BuildContext context) {
  if (!isAndroidPlatform) return const SizedBox.shrink();
  final strings = AndroidStrings.of(context);
  return ValueListenableBuilder<bool>(
    valueListenable: resumeOnCarConnect,
    builder: (context, enabled, _) => OngakuSettingsRow(
      title: strings.resumeOnCar,
      description: strings.resumeOnCarHelp,
      icon: Icons.directions_car_rounded,
      onTap: () => setResumeOnCarConnect(!enabled),
      trailing: Switch(value: enabled, onChanged: setResumeOnCarConnect),
    ),
  );
}
