class BranchRef {
  const BranchRef(this.fullName, this.name, this.remote);

  final String fullName;
  final String name;
  final String? remote;
}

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
