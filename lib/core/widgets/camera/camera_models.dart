enum ZapiCapturedMediaKind {
  photos,
  video,
}

class ZapiCapturedMedia {
  const ZapiCapturedMedia({
    required this.kind,
    required this.paths,
  });

  final ZapiCapturedMediaKind kind;
  final List<String> paths;
}
