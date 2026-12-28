// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// InjectableConfigGenerator
// **************************************************************************

// ignore_for_file: type=lint
// coverage:ignore-file

// ignore_for_file: no_leading_underscores_for_library_prefixes

import 'package:example_desktop/gx_di.dart' as _i175;
import 'package:example_module_catalog/gx_injection.module.dart' as _i2;
import 'package:example_module_profile/gx_injection.module.dart' as _i64;
import 'package:get_it/get_it.dart' as _i174;
import 'package:injectable/injectable.dart' as _i526;

extension GetItInjectableX on _i174.GetIt {
  // initializes the registration of main-scope dependencies inside of GetIt
  Future<_i174.GetIt> initGx({
    String? environment,
    _i526.EnvironmentFilter? environmentFilter,
  }) async {
    final gh = _i526.GetItHelper(this, environment, environmentFilter);
    await _i2.ExampleModuleCatalogPackageModule().init(gh);
    await _i64.ExampleModuleProfilePackageModule().init(gh);
    gh.lazySingleton<_i175.GxHost>(() => _i175.GxHost());
    return this;
  }
}
