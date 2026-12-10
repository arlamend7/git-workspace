import 'dart:io';

import '../../../domains/repositories/models/checkout.dart';
import '../../../domains/repositories/models/clone_request.dart';
import '../../../domains/repositories/models/git_failure.dart';
import '../../git/git_cli.dart';
import 'local_discovery.dart';

class LocalClone {
  const LocalClone(
    this.git, {
    this.allowLocalSource = false,
    this.credentialArguments,
  });
  final GitCli git;
  final List<String> Function(String url, {String? accountId})?
  credentialArguments;
  final bool allowLocalSource;

  Future<Checkout> call(CloneRequest request) async {
    final url = request.url.trim();
    final localSource = allowLocalSource && await Directory(url).exists();
    final name = localSource
        ? Directory(url).uri.pathSegments.where((part) => part.isNotEmpty).last
        : CloneRequest.checkoutName(url);
    if (name == null) {
      throw const GitFailure(
        'Enter an HTTPS or SSH repository URL without embedded credentials.',
      );
    }
    final credentialArgs = credentialArguments?.call(
      url,
      accountId: request.accountId,
    );
    if (request.accountId != null && credentialArgs == null) {
      throw const GitFailure('Account-specific clone is unavailable.');
    }
    final root = Directory(request.destination);
    if (!root.isAbsolute || !await root.exists()) {
      throw const GitFailure('Choose an existing absolute destination folder.');
    }
    final parent = await root.resolveSymbolicLinks();
    final separator = Platform.pathSeparator;
    final target = '$parent$separator$name';
    final lock = File('$parent$separator.git-workspace-clone-$name.lock');
    try {
      await lock.create(exclusive: true);
    } on FileSystemException {
      throw const GitFailure(
        'A clone is already reserved at this location, or the folder is not writable.',
      );
    }
    Directory? staging;
    try {
      if (await FileSystemEntity.type(target, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw const GitFailure(
          'A file or folder already exists at the clone destination.',
        );
      }
      staging = await Directory(parent).createTemp('.git-workspace-clone-');
      final checkout = '${staging.path}${separator}checkout';
      await git.require(
        [...?credentialArgs, 'clone', '--', url, checkout],
        failure: 'Git could not clone this repository. Check the URL, access, and Git credentials.',
      );
      if (await FileSystemEntity.type(target, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw const GitFailure(
          'The destination appeared while Git was cloning.',
        );
      }
      await Directory(checkout).rename(target);
      final repo = await LocalDiscovery(git).inspect(target);
      if (repo == null) {
        throw GitFailure(
          'Clone finished at $target but could not be read. Add it as a monitored folder and refresh.',
        );
      }
      return repo;
    } finally {
      if (staging != null) await staging.delete(recursive: true);
      await lock.delete();
    }
  }
}
