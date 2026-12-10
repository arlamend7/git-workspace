class CatalogRepository {
  const CatalogRepository(this.name, this.url, this.accountIds);
  final String name;
  final String url;
  final List<String> accountIds;
}
