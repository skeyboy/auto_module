// dart format width=80
// GENERATED CODE - DO NOT MODIFY BY HAND

// **************************************************************************
// AutoRouterGenerator
// **************************************************************************

// ignore_for_file: type=lint
// coverage:ignore-file

part of 'gx_routes.dart';

/// generated route for
/// [ProfileAccountPage]
class ProfileAccountRoute extends PageRouteInfo<void> {
  const ProfileAccountRoute({List<PageRouteInfo>? children})
    : super(ProfileAccountRoute.name, initialChildren: children);

  static const String name = 'ProfileAccountRoute';

  static PageInfo page = PageInfo(
    name,
    builder: (data) {
      return const ProfileAccountPage();
    },
  );
}

/// generated route for
/// [ProfileFilterPage]
class ProfileFilterRoute extends PageRouteInfo<ProfileFilterRouteArgs> {
  ProfileFilterRoute({
    Key? key,
    OrderStatus? status,
    int page = 1,
    List<String>? tags,
    List<PageRouteInfo>? children,
  }) : super(
         ProfileFilterRoute.name,
         args: ProfileFilterRouteArgs(
           key: key,
           status: status,
           page: page,
           tags: tags,
         ),
         rawQueryParams: {'status': status, 'page': page, 'tags': tags},
         initialChildren: children,
       );

  static const String name = 'ProfileFilterRoute';

  static PageInfo page = PageInfo(
    name,
    builder: (data) {
      final queryParams = data.queryParams;
      final args = data.argsAs<ProfileFilterRouteArgs>(
        orElse: () => ProfileFilterRouteArgs(
          status: queryParams.get('status'),
          page: queryParams.getInt('page', 1),
          tags: queryParams.optList('tags'),
        ),
      );
      return ProfileFilterPage(
        key: args.key,
        status: args.status,
        page: args.page,
        tags: args.tags,
      );
    },
  );
}

class ProfileFilterRouteArgs {
  const ProfileFilterRouteArgs({
    this.key,
    this.status,
    this.page = 1,
    this.tags,
  });

  final Key? key;

  final OrderStatus? status;

  final int page;

  final List<String>? tags;

  @override
  String toString() {
    return 'ProfileFilterRouteArgs{key: $key, status: $status, page: $page, tags: $tags}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! ProfileFilterRouteArgs) return false;
    return key == other.key &&
        status == other.status &&
        page == other.page &&
        const ListEquality<String>().equals(tags, other.tags);
  }

  @override
  int get hashCode =>
      key.hashCode ^
      status.hashCode ^
      page.hashCode ^
      const ListEquality<String>().hash(tags);
}

/// generated route for
/// [ProfileLoginPage]
class ProfileLoginRoute extends PageRouteInfo<void> {
  const ProfileLoginRoute({List<PageRouteInfo>? children})
    : super(ProfileLoginRoute.name, initialChildren: children);

  static const String name = 'ProfileLoginRoute';

  static PageInfo page = PageInfo(
    name,
    builder: (data) {
      return const ProfileLoginPage();
    },
  );
}

/// generated route for
/// [ProfileOrderPage]
class ProfileOrderRoute extends PageRouteInfo<ProfileOrderRouteArgs> {
  ProfileOrderRoute({
    Key? key,
    required int id,
    String? source,
    List<PageRouteInfo>? children,
  }) : super(
         ProfileOrderRoute.name,
         args: ProfileOrderRouteArgs(key: key, id: id, source: source),
         rawPathParams: {'id': id},
         rawQueryParams: {'source': source},
         initialChildren: children,
       );

  static const String name = 'ProfileOrderRoute';

  static PageInfo page = PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final queryParams = data.queryParams;
      final args = data.argsAs<ProfileOrderRouteArgs>(
        orElse: () => ProfileOrderRouteArgs(
          id: pathParams.getInt('id'),
          source: queryParams.optString('source'),
        ),
      );
      return ProfileOrderPage(key: args.key, id: args.id, source: args.source);
    },
  );
}

class ProfileOrderRouteArgs {
  const ProfileOrderRouteArgs({this.key, required this.id, this.source});

  final Key? key;

  final int id;

  final String? source;

  @override
  String toString() {
    return 'ProfileOrderRouteArgs{key: $key, id: $id, source: $source}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! ProfileOrderRouteArgs) return false;
    return key == other.key && id == other.id && source == other.source;
  }

  @override
  int get hashCode => key.hashCode ^ id.hashCode ^ source.hashCode;
}
