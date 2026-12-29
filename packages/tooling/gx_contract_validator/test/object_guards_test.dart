import 'package:gx_contract_validator/gx_contract_validator.dart';
import 'package:test/test.dart';

void main() {
  const v = ContractValidator();
  const modules = [
    {'id': 'shop'},
  ];
  const endpoints = {
    'shop': [
      {
        'id': 'shop.detail',
        'kind': 'route',
        'path': '/shop',
        'guards': ['owner', 'old'],
      },
    ],
  };
  const guards = {
    'shop': [
      (
        name: 'old',
        source: "void registerGuard(r,s)=>r.addGuard('old', check);",
      ),
    ],
  };
  test('mixed guards share a graph, including transitive builtins', () {
    final plan = v.validate(
      'mobile',
      modules,
      endpoints: endpoints,
      guards: guards,
      objectGuards: const {
        'shop': [
          (id: 'owner', dependsOn: ['role_staff']),
        ],
      },
    );
    expect(plan.builtins, ['role_staff', 'signed_in']);
    expect(plan.manifest.single['guards'], ['owner', 'old']);
  });
  test('reject conflicts, missing dependencies, and object guard cycles', () {
    for (final spec in <({String id, List<String> dependsOn})>[
      (id: 'old', dependsOn: []),
      (id: 'owner', dependsOn: ['missing']),
      (id: 'owner', dependsOn: ['owner']),
    ]) {
      expect(
        () => v.validate(
          'mobile',
          modules,
          endpoints: endpoints,
          guards: guards,
          objectGuards: {
            'shop': [spec],
          },
        ),
        throwsStateError,
      );
    }
  });
}
