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
