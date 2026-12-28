import 'package:gx_contract_validator/gx_contract_validator.dart';
import 'package:test/test.dart';

const validator = ContractValidator();
const page = {
  'id': 'a.page',
  'kind': 'route',
  'path': '/items/:id',
  'params': {'id': 'int'},
};

void main() {
  test('stable capability order, duplicate providers, missing and cyclic', () {
    final consumer = {
      'id': 'a',
      'requires': ['db'],
    };
    final provider = {
      'id': 'b',
      'provides': ['db'],
    };
    expect(validateGraph([consumer, provider]), [provider, consumer]);
    expect(() => validateGraph([consumer]), throwsStateError);
    expect(
      () => validateGraph([
        provider,
        {...provider, 'id': 'c'},
      ]),
      throwsStateError,
    );
    expect(
      () => validateGraph([
        {
          ...consumer,
          'provides': ['db'],
        },
      ]),
      throwsStateError,
    );
  });
  test('cross-module conflicts and ownership', () {
    for (final row in [
      page,
      {...page, 'id': 'a.other'},
      {
        ...page,
        'id': 'b.item',
        'path': '/items/:other',
        'params': {'other': 'String'},
      },
    ]) {
      expect(
        () => validator.validate(
          'mobile',
          [
            {'id': 'a'},
            {'id': 'b'},
          ],
          endpoints: {
            'a': [page],
            'b': [row],
          },
        ),
        throwsStateError,
      );
    }
    expect(
      () => validator.validate(
        'mobile',
        [
          {'id': 'a'},
        ],
        endpoints: {
          'a': [
            page,
            {'id': 'a.page', 'kind': 'action'},
          ],
        },
      ),
      throwsStateError,
    );
  });
  test('legacy metadata and typed query fields', () {
    final row = {
      ...page,
      'id': 'a.more',
      'path': '/other/:id',
      'pathParams': ['id'],
      'params': {
        'id': 'int',
        'tags': 'List<String>?',
        'status': 'Status',
        'page': 'int',
        'ratio': 'double',
        'flag': 'bool?',
        'score': 'num?',
      },
      'required': ['id'],
      'enums': {
        'status': ['draft', 'published'],
      },
      'defaults': {'page': 1, 'status': 'draft'},
      'separators': {'tags': '|'},
    };
    expect(
      validator
          .validate(
            'mobile',
            [
              {'id': 'a'},
            ],
            endpoints: {
              'a': [page, row],
            },
          )
          .manifest,
      hasLength(2),
    );
    for (final change in [
      {'path': '/:id/:id'},
      {'params': {}},
      {
        'params': {'id': 'String?'},
      },
      {
        'params': {'id': 'Unknown'},
      },
      {
        'pathParams': ['other'],
      },
      {
        'pathParams': ['id', 'id'],
      },
      {
        'defaults': {'page': '1'},
      },
      {'enums': {}},
      {
        'separators': {'page': ','},
      },
      {
        'required': ['missing'],
      },
    ]) {
      expect(
        () => validator.validate(
          'mobile',
          [
            {'id': 'a'},
          ],
          endpoints: {
            'a': [
              {...row, ...change},
            ],
          },
        ),
        throwsStateError,
        reason: '$change',
      );
    }
  });
  test('reject invalid codec metadata before emission', () {
    for (final patch in <Map<String, dynamic>>[
      {'kind': 'invalid'},
      {'required': <String>[]},
      {
        'defaults': {'id': 1},
      },
      {
        'params': {'id': 'int', 'tags': 'List<String>?'},
      },
      {
        'params': {'id': 'int', 'tags': 'List<String>?'},
        'separators': {'tags': '||'},
      },
      {
        'params': {'id': 'int', 'page': 'int'},
        'defaults': {'page': 1},
        'required': ['id', 'page'],
      },
    ]) {
      expect(
        () => validator.validate(
          'mobile',
          [
            {'id': 'a'},
          ],
          endpoints: {
            'a': [
              {...page, ...patch},
            ],
          },
        ),
        throwsStateError,
      );
    }
  });
  const legacy = '''
void decoy(r) { r.addGuard('wrong', allow); }
void registerGuard(GxRegistry registry, GxServices services) {
  // registry.addGuard('wrong', allow);
  registry.addGuard('legacy_review', (args) async => false, dependsOn: []);
}''';
  final old = (name: 'legacy_review', source: legacy);
  final gate = (
    name: 'gate',
    source: "void registerGuard(r,s) => r.addGuard('gate', check, dependsOn: const <String>['legacy_review','role_staff','permission_view','custom']);",
  );
  test(
    'real registration, transitive session policies, merged module guards',
    () {
      final plan = validator.validate(
        'mobile',
        [
          {
            'id': 'a',
            'guards': ['gate'],
            'externalGuards': ['custom'],
          },
        ],
        endpoints: {
          'a': [
            {
              ...page,
              'guards': ['gate', 'custom'],
            },
          ],
        },
        guards: {
          'a': [old, gate],
        },
      );
      expect(plan.builtins, ['permission_view', 'role_staff', 'signed_in']);
      expect(plan.manifest.single['guards'], ['gate', 'custom']);
    },
  );
  test(
    'missing, reserved, duplicate, mismatch, cycle and dynamic guard checks',
    () {
      for (final files in [
        [gate],
        [old, old],
        [(name: 'other', source: legacy)],
        [
          (
            name: 'signed_in',
            source: legacy.replaceAll('legacy_review', 'signed_in'),
          ),
        ],
        [gate, (name: old.name, source: legacy.replaceAll('[]', "['gate']"))],
        [(name: old.name, source: legacy.replaceAll('[]', 'computed'))],
        [(name: old.name, source: legacy.replaceAll("'legacy_review'", 'key'))],
        [
          (
            name: old.name,
            source: legacy.replaceAll(
              '  registry.addGuard',
              '  void helper() => registry.addGuard',
            ),
          ),
        ],
      ]) {
        expect(
          () => validator.validate(
            'mobile',
            [
              {'id': 'a'},
            ],
            endpoints: {},
            guards: {'a': files},
            externalGuards: ['custom'],
          ),
          throwsStateError,
          reason: '$files',
        );
      }
    },
  );
}
