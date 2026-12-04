import 'package:drift/drift.dart';

QueryExecutor openPlatformConnection({bool shareAcrossIsolates = true}) {
  throw UnsupportedError('No suitable database implementation found for this platform.');
}
