class BranchRef {
  const BranchRef(
    this.fullName,
    this.name,
    this.remote, {
    this.isCurrent = false,
  });

  final String fullName;
  final String name;
  final String? remote;
  final bool isCurrent;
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
