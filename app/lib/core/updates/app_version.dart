/// Versión de BoxHome instalada.
///
/// Debe coincidir con `version:` de `pubspec.yaml` (sin el `+build`): lo
/// verifican `test/update_checker_test.dart` y el workflow de GitHub Releases,
/// que además exige que el tag `vX.Y.Z` sea igual.
const String kBoxHomeVersion = '0.2.2';

/// Versión semántica `MAJOR.MINOR.PATCH[-prerelease][+build]`.
///
/// Se usa para comparar la versión instalada con la última publicada en
/// GitHub Releases. Una prerelease (`0.3.0-beta.1`) es menor que su versión
/// final (`0.3.0`); el `+build` se ignora al comparar.
class AppVersion implements Comparable<AppVersion> {
  const AppVersion(this.major, this.minor, this.patch, [this.preRelease = '']);

  final int major;
  final int minor;
  final int patch;
  final String preRelease;

  static final RegExp _pattern = RegExp(
    r'^v?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$',
  );

  /// Interpreta `v1.2.3`, `1.2.3`, `1.2.3-beta.1` o `1.2.3+4`.
  /// Devuelve `null` si el texto no es una versión válida.
  static AppVersion? tryParse(String raw) {
    final match = _pattern.firstMatch(raw.trim());
    if (match == null) return null;
    return AppVersion(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
      match.group(4) ?? '',
    );
  }

  static final AppVersion current = tryParse(kBoxHomeVersion)!;

  bool get isPreRelease => preRelease.isNotEmpty;

  bool operator >(AppVersion other) => compareTo(other) > 0;

  @override
  int compareTo(AppVersion other) {
    for (final diff in [
      major - other.major,
      minor - other.minor,
      patch - other.patch,
    ]) {
      if (diff != 0) return diff.sign;
    }
    if (preRelease == other.preRelease) return 0;
    if (preRelease.isEmpty) return 1;
    if (other.preRelease.isEmpty) return -1;
    return _comparePreRelease(preRelease, other.preRelease);
  }

  /// Comparación de identificadores de prerelease según SemVer 2.0.
  static int _comparePreRelease(String a, String b) {
    final pa = a.split('.');
    final pb = b.split('.');
    for (var i = 0; i < pa.length && i < pb.length; i++) {
      final na = int.tryParse(pa[i]);
      final nb = int.tryParse(pb[i]);
      final int cmp;
      if (na != null && nb != null) {
        cmp = na.compareTo(nb);
      } else if (na != null) {
        cmp = -1;
      } else if (nb != null) {
        cmp = 1;
      } else {
        cmp = pa[i].compareTo(pb[i]);
      }
      if (cmp != 0) return cmp.sign;
    }
    return pa.length.compareTo(pb.length).sign;
  }

  @override
  bool operator ==(Object other) =>
      other is AppVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch, preRelease);

  @override
  String toString() =>
      '$major.$minor.$patch${preRelease.isEmpty ? '' : '-$preRelease'}';
}
