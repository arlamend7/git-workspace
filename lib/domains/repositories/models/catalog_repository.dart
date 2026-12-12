class CatalogRepository {
  const CatalogRepository(
    this.name,
    this.url,
    this.accountIds, {
    this.cloneUrls = const {},
  });
  final String name;
  final String url;
  final List<String> accountIds;
  final Map<String, String> cloneUrls;
}
