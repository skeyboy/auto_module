import 'package:gx_contract_validator/gx_contract_validator.dart';

void main() {
  final plan = const ContractValidator().validate(
    'mobile',
    [
      {
        'id': 'shop',
        'guards': ['member'],
      },
    ],
    endpoints: {
      'shop': [
        {
          'id': 'shop.item',
          'kind': 'route',
          'path': '/items/:id',
          'params': {'id': 'int'},
          'pathParams': ['id'],
        },
      ],
    },
    guards: {
      'shop': [
        (
          name: 'member',
          source: '''
void registerGuard(GxRegistry registry, GxServices services) {
  registry.addGuard('member', (_) => false, dependsOn: ['signed_in']);
}
''',
        ),
      ],
    },
  );
  print(plan.manifest);
}
