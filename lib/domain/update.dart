/// Logika murni cek pembaruan: membandingkan versi dan memilih berkas unduhan
/// yang cocok dari rilis GitHub.
library;

/// Membandingkan "1.20.0" dengan "v1.19.3": positif bila [a] lebih baru.
int compareVersions(String a, String b) {
  List<int> parts(String v) => v
      .trim()
      .replaceFirst(RegExp(r'^[vV]'), '')
      .split(RegExp(r'[+-]'))
      .first
      .split('.')
      .map((p) => int.tryParse(p) ?? 0)
      .toList();
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d;
  }
  return 0;
}

class ReleaseAsset {
  const ReleaseAsset(this.name, this.url, this.size);
  final String name, url;
  final int size;
}

class ReleaseInfo {
  const ReleaseInfo({
    required this.version,
    required this.pageUrl,
    this.notes = '',
    this.assets = const [],
  });
  final String version, pageUrl, notes;
  final List<ReleaseAsset> assets;
}

/// Dari JSON `GET /repos/{owner}/{repo}/releases/latest`. Null bila bukan
/// rilis yang layak (draf, pra-rilis, atau data rusak).
ReleaseInfo? parseRelease(Object? j) {
  if (j is! Map) return null;
  if (j['draft'] == true || j['prerelease'] == true) return null;
  final tag = j['tag_name'];
  final page = j['html_url'];
  if (tag is! String || page is! String) return null;
  return ReleaseInfo(
    version: tag.replaceFirst(RegExp(r'^[vV]'), ''),
    pageUrl: page,
    notes: (j['body'] as String? ?? '').trim(),
    assets: [
      for (final a in (j['assets'] as List? ?? const []))
        if (a is Map &&
            a['name'] is String &&
            a['browser_download_url'] is String)
          ReleaseAsset(
            a['name'] as String,
            a['browser_download_url'] as String,
            (a['size'] as num?)?.toInt() ?? 0,
          ),
    ],
  );
}

/// Jenis pemasangan aplikasi yang sedang berjalan.
enum InstallKind {
  androidArm64,
  androidArm,
  androidX64,
  android,
  deb,
  tarball,
  windows,
  other,
}

/// Berkas unduhan yang cocok untuk [kind]. APK per arsitektur dipilih bila
/// ada, selain itu APK universal. Null bila tidak ada (buka halaman rilis).
ReleaseAsset? assetFor(ReleaseInfo r, InstallKind kind) {
  ReleaseAsset? find(bool Function(String n) ok) {
    for (final a in r.assets) {
      if (ok(a.name.toLowerCase())) return a;
    }
    return null;
  }

  ReleaseAsset? universal() => find(
    (n) =>
        n.endsWith('.apk') &&
        !n.contains('arm64') &&
        !n.contains('armeabi') &&
        !n.contains('x86'),
  );
  return switch (kind) {
    InstallKind.androidArm64 =>
      find((n) => n.endsWith('.apk') && n.contains('arm64')) ?? universal(),
    InstallKind.androidArm =>
      find((n) => n.endsWith('.apk') && n.contains('armeabi')) ?? universal(),
    InstallKind.androidX64 =>
      find((n) => n.endsWith('.apk') && n.contains('x86_64')) ?? universal(),
    InstallKind.android => universal(),
    InstallKind.deb => find((n) => n.endsWith('.deb')),
    InstallKind.tarball => find((n) => n.endsWith('linux-x64.tar.gz')),
    InstallKind.windows => find((n) => n.endsWith('setup.exe')),
    InstallKind.other => null,
  };
}
