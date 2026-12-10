import '../models/checkout.dart';
import '../models/clone_request.dart';

typedef CloneRepository = Future<Checkout> Function(CloneRequest request);
