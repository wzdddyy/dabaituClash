final class ReleaseVersion implements Comparable<ReleaseVersion> {
  const ReleaseVersion(
    this.major,
    this.minor,
    this.patch, {
    this.pre,
    this.build,
  });

  final int major;
  final int minor;
  final int patch;
  final int? pre;
  final int? build;

  bool get isPublished => true;

  static final _tag = RegExp(
    r'^v?(\d+)\.(\d+)\.(\d+)(?:-pre\.(\d+))?(?:\+(\d+))?$',
  );

  static ReleaseVersion? tryParse(String tag) {
    final match = _tag.firstMatch(tag);
    if (match == null) {
      return null;
    }
    return ReleaseVersion(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
      pre: match[4] == null ? null : int.parse(match[4]!),
      build: match[5] == null ? null : int.parse(match[5]!),
    );
  }

  @override
  int compareTo(ReleaseVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);
    if (pre != other.pre) {
      if (pre == null) return 1;
      if (other.pre == null) return -1;
      return pre!.compareTo(other.pre!);
    }
    if (build == other.build) return 0;
    if (build == null) return 1;
    if (other.build == null) return -1;
    return build!.compareTo(other.build!);
  }

  bool operator >(ReleaseVersion other) => compareTo(other) > 0;

  bool operator <(ReleaseVersion other) => compareTo(other) < 0;

  @override
  bool operator ==(Object other) =>
      other is ReleaseVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch, pre, build);

  @override
  String toString() {
    final buffer = StringBuffer('$major.$minor.$patch');
    if (pre != null) buffer.write('-pre.$pre');
    if (build != null) buffer.write('+$build');
    return buffer.toString();
  }
}
