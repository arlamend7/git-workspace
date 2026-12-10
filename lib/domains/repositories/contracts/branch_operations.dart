import '../models/branch_ref.dart';

abstract interface class BranchOperations {
  Future<List<BranchRef>> listBranches(String path);
  Future<void> checkoutBranch(String path, BranchRef branch);
  Future<void> createBranch(
    String path,
    String name,
    String base, {
    required bool checkout,
  });
}
