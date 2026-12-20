import 'package:dartpollo_mock/dartpollo_mock.dart';
import 'package:test/test.dart';

import 'ask.dart';
import 'schema.dart';

void main() {
  final api = MockApi(shopSchema);
  late MockLink mock;

  setUp(() => mock = api.link());

  group('values', () {
    test('fit the names and types', () async {
      final data = await mock.ask('''
        { users { firstName lastName name email phone avatarUrl website
            createdAt role address { street city postcode } } }
      ''');
      final users = (data['users']! as List).cast<Json>();
      expect(users, hasLength(10));
      for (final user in users) {
        expect(user['name'], '${user['firstName']} ${user['lastName']}');
        expect(user['email'], endsWith('@example.com'));
        expect(user['phone'], matches(r'^\+1 \d{3} 555 01\d\d$'));
        expect(user['avatarUrl'], startsWith('https://example.com/images/'));
        expect(user['website'], startsWith('https://example.com/'));
        expect(DateTime.parse(user['createdAt']! as String).isUtc, isTrue);
      }
      expect({for (final user in users) user['email']}, hasLength(10));
    });

    test('are the same for one seed and differ for another', () async {
      const query = '{ users { id name email role createdAt } }';
      expect(await api.link().ask(query), await mock.ask(query));
      final other = MockApi(shopSchema, settings: const MockSettings(seed: 2));
      expect(await other.link().ask(query), isNot(await mock.ask(query)));
    });

    test('do not depend on the order of requests or platform', () async {
      await mock.ask('{ users { name } posts { nodes { title } } }');
      expect(
        await mock.ask(
          '{ user(id: "User-3") { name role createdAt } '
          'post(id: "Post-9") { title likes price status tags } }',
        ),
        {
          'user': {
            'name': 'Leila Torres',
            'role': 'MEMBER',
            'createdAt': '2025-07-23T23:10:00Z',
          },
          'post': {
            'title': 'Simple Workshop',
            'likes': 18021,
            'price': 136.61,
            'status': 'ACTIVE',
            'tags': ['Education', 'Nature', 'Wellness'],
          },
        },
      );
    });

    test('of one object are the same everywhere', () async {
      final data = await mock.ask('''
        { post(id: "Post-4") { title author { id name } authorId }
          node(id: "Post-4") { __typename ... on Post { title } }
          posts(first: 50) { nodes { id title author { name } } } }
      ''');
      final post = data['post']! as Json;
      expect(data['node'], {'__typename': 'Post', 'title': post['title']});
      final nodes = ((data['posts']! as Json)['nodes']! as List).cast<Json>();
      final same = nodes.singleWhere((p) => p['id'] == 'Post-4');
      expect(same['title'], post['title']);
      final author = post['author']! as Json;
      expect((same['author']! as Json)['name'], author['name']);
      expect(post['authorId'], author['id']);
    });

    test('a custom scalar without a rule says how to add one', () async {
      expect(api.scalarsWithoutRule, ['Grid']);
      final errors = await mock.errors('{ map { cells } }');
      expect(errors.single, contains('no rule for the custom scalar "Grid"'));
      expect(errors.single, contains('scalars:\n  Grid:'));

      final fixed = MockApi(
        shopSchema,
        settings: const MockSettings(
          scalars: {'Grid': MockValue.pattern('#x?')},
        ),
      );
      expect(fixed.scalarsWithoutRule, isEmpty);
      final data = await fixed.link().ask('{ map { cells } }');
      expect((data['map']! as Json)['cells'], matches(r'^\dx[a-z]$'));
    });

    test('nullChance makes nullable fields null', () async {
      final empty = MockApi(
        shopSchema,
        settings: const MockSettings(nullChance: 1),
      );
      final data = await empty.link().ask(
        '{ viewer { name phone address { city } } }',
      );
      final viewer = data['viewer']! as Json;
      expect(viewer['name'], isNotNull);
      expect(viewer['phone'], isNull);
      expect(viewer['address'], isNull);
    });
  });

  group('finding', () {
    test('any ID and other arguments work', () async {
      final data = await mock.ask('''
        { a: user(id: "42") { id name } b: user(id: "42") { name }
          c: user(email: "me@example.com") { id email name }
          category(id: 7) { id }
          nodes(ids: ["Post-1", "nope", "User-2"]) { id __typename } }
      ''');
      expect((data['a']! as Json)['id'], '42');
      expect((data['b']! as Json)['name'], (data['a']! as Json)['name']);
      final byEmail = data['c']! as Json;
      expect(byEmail['email'], 'me@example.com');
      expect((data['category']! as Json)['id'], 7);
      expect(data['nodes'], [
        {'id': 'Post-1', '__typename': 'Post'},
        null,
        {'id': 'User-2', '__typename': 'User'},
      ]);
      final again = await mock.ask(
        r'query ($id: ID!) { user(id: $id) { email name } }',
        {'id': byEmail['id']},
      );
      expect(again['user'], {
        'email': 'me@example.com',
        'name': byEmail['name'],
      });
    });

    test('both sides of a relation agree', () async {
      final data = await mock.ask('''
        { user(id: "User-3") { posts(first: 20) { totalCount nodes {
            author { id } comments { post { id } } id } } }
          categories { id parent { id } children { id parent { id } } } }
      ''');
      final posts = (data['user']! as Json)['posts']! as Json;
      expect(posts['totalCount'], 5);
      for (final post in (posts['nodes']! as List).cast<Json>()) {
        expect(post['author'], {'id': 'User-3'});
        final comments = (post['comments']! as List).cast<Json>();
        expect(comments, hasLength(5));
        expect(comments.map((c) => (c['post']! as Json)['id']).toSet(), {
          post['id'],
        });
      }
      for (final item in (data['categories']! as List).cast<Json>()) {
        for (final child in (item['children']! as List).cast<Json>()) {
          expect(child['parent'], {'id': item['id']});
        }
      }
    });
  });

  group('lists', () {
    test('Relay paging walks over every item once', () async {
      final seen = <Object?>[];
      Object? after;
      while (true) {
        final data = await mock.ask(
          r'query ($after: String) { posts(first: 15, after: $after) { '
          'totalCount edges { cursor node { id } } '
          'pageInfo { hasNextPage hasPreviousPage startCursor endCursor } } }',
          {'after': after},
        );
        final page = data['posts']! as Json;
        expect(page['totalCount'], 50);
        final edges = (page['edges']! as List).cast<Json>();
        seen.addAll(edges.map((e) => (e['node']! as Json)['id']));
        final info = page['pageInfo']! as Json;
        expect(info['hasPreviousPage'], after != null);
        expect(info['startCursor'], edges.first['cursor']);
        expect(info['endCursor'], edges.last['cursor']);
        if (info['hasNextPage'] != true) break;
        after = info['endCursor'];
      }
      expect(seen, hasLength(50));
      expect(seen.toSet(), hasLength(50));
    });

    test('last, before, offset, page and limits work', () async {
      final data = await mock.ask('''
        { posts(last: 2) { nodes { id } pageInfo { hasNextPage } }
          post(id: "Post-1") { all: comments { id } two: comments(limit: 2, offset: 1) { id } }
          userPage(page: 2, pageSize: 4) { items { id } total page hasMore }
          none: posts(first: 0) { nodes { id } } }
      ''');
      expect((data['posts']! as Json)['nodes'], [
        {'id': 'Post-49'},
        {'id': 'Post-50'},
      ]);
      final post = data['post']! as Json;
      expect(post['two'], (post['all']! as List).sublist(1, 3));
      expect(data['userPage'], {
        'items': [
          for (final n in [5, 6, 7, 8]) {'id': 'User-$n'},
        ],
        'total': 10,
        'page': 2,
        'hasMore': true,
      });
      expect((data['none']! as Json)['nodes'], isEmpty);
      expect(await mock.errors('{ posts(first: -1) { totalCount } }'), [
        '"first" must not be negative.',
      ]);
      expect(await mock.errors('{ posts(after: "x") { totalCount } }'), [
        '"x" is not a cursor of this list.',
      ]);
    });

    test('filters compare fields', () async {
      final data = await mock.ask('''
        { active: posts(first: 50, status: ACTIVE) { totalCount nodes { status } }
          mine: posts(authorId: "User-2") { nodes { author { id } } }
          some: posts(first: 50, filter: { status: { in: [DRAFT] }, likes: { gt: 100 } }) {
            nodes { status likes } }
          either: posts(first: 50, filter: { or: [{ status: { eq: DRAFT } }, { status: { eq: ACTIVE } }] }) {
            nodes { status } }
          found: userPage(search: "example.com") { total }
          missing: userPage(search: "zzzz") { items { id } total } }
      ''');
      List<Json> nodes(String key) =>
          ((data[key]! as Json)['nodes']! as List).cast<Json>();
      expect(nodes('active'), isNotEmpty);
      expect(nodes('active').map((p) => p['status']).toSet(), {'ACTIVE'});
      expect(nodes('mine'), hasLength(5));
      expect(
        nodes('mine').toSet().map((p) => p['author']),
        everyElement({'id': 'User-2'}),
      );
      expect(nodes('some'), isNotEmpty);
      expect(nodes('some').map((p) => p['status']).toSet(), {'DRAFT'});
      expect(
        nodes('some').map((p) => p['likes']),
        everyElement(greaterThan(100)),
      );
      expect(nodes('either').map((p) => p['status']).toSet(), {
        'DRAFT',
        'ACTIVE',
      });
      expect(data['found'], {'total': 10});
      expect(data['missing'], {'items': <Object?>[], 'total': 0});
    });

    test('unions show every type, or the one that is asked for', () async {
      final data = await mock.ask('''
        { search(text: "any") { __typename }
          posts: search(text: "any", type: "POST") { __typename } banners { text } }
      ''');
      Set<Object?> types(String key) => {
        for (final item in data[key]! as List) (item as Json)['__typename'],
      };
      expect(types('search'), {'User', 'Post'});
      expect(types('posts'), {'Post'});
      expect(data['banners'], hasLength(10));
    });
  });

  group('settings', () {
    test('fix values by type, field, ID and operation', () async {
      final fixed = MockApi(
        shopSchema,
        settings: const MockSettings(
          types: {
            'Dated': MockType(fields: {'createdAt': '2020-01-01T00:00:00Z'}),
            'User': MockType(
              count: 3,
              fields: {
                'role': 'ADMIN',
                'website': null,
                'phone': MockValue.oneOf(['1', '2']),
                'address': {'city': 'Bandung'},
              },
              records: [
                {'id': 'ada', 'name': 'Ada'},
                {'name': 'Second'},
              ],
            ),
            'Post': MockType(
              fields: {
                'author': 'ada',
                'likes': MockValue.between(5, 6),
                'title': MockValue.custom(_title),
              },
            ),
            'SearchResult': MockType(members: ['User']),
          },
          operations: {
            'Special': {
              'me': {'name': 'Only here'},
              'users': [
                {'name': 'One'},
              ],
            },
          },
        ),
      );
      final link = fixed.link();
      final data = await link.ask('''
        { users { id name role website phone createdAt address { city street } }
          post(id: "Post-1") { title likes author { id name } }
          search(text: "") { __typename } }
      ''');
      final users = (data['users']! as List).cast<Json>();
      expect(users.map((u) => u['id']), ['ada', 'User-2', 'User-3']);
      expect(users.map((u) => u['name']).take(2), ['Ada', 'Second']);
      expect(users.map((u) => u['role']).toSet(), {'ADMIN'});
      expect(users.map((u) => u['website']).toSet(), {null});
      expect(users.map((u) => u['phone']), everyElement(isIn(['1', '2'])));
      expect(users.first['createdAt'], '2020-01-01T00:00:00Z');
      expect((users.first['address']! as Json)['city'], 'Bandung');
      expect((users.first['address']! as Json)['street'], isNotEmpty);
      final post = data['post']! as Json;
      expect(post['title'], 'Post Post-1');
      expect(post['likes'], isIn([5, 6]));
      expect(post['author'], {'id': 'ada', 'name': 'Ada'});
      expect(data['search'], everyElement({'__typename': 'User'}));

      final special = await link.ask(
        'query Special { me: viewer { id name } users { id name } }',
      );
      expect(special['me'], {'id': 'ada', 'name': 'Only here'});
      expect(special['users'], [
        {'id': 'ada', 'name': 'One'},
      ]);
      expect(await link.ask('{ viewer { name } }'), {
        'viewer': {'name': 'Ada'},
      });
    });

    test('mistakes are listed with a hint', () {
      expect(
        () => MockApi(
          shopSchema,
          settings: const MockSettings(
            scalars: {'Moneyy': '1'},
            types: {
              'Usr': MockType(),
              'User': MockType(
                fields: {'nme': 'x', 'role': 'ADMN', 'name': null},
              ),
              'Banner': MockType(records: [{}]),
            },
            mutations: {'likePst': MockMutation(MutationAction.update)},
            failures: [MockFailure(field: 'User.emal', error: 'x')],
          ),
        ),
        throwsA(
          isA<MockSettingsException>().having((e) => e.problems, 'problems', [
            'scalars.Moneyy: The schema has no scalar "Moneyy". Did you mean "Money"?',
            'types.Usr: The schema has no type "Usr". Did you mean "User"?',
            'types.User.fields.nme: Type "User" has no field "nme". Did you mean "name"?',
            'types.User.fields.role: Enum "Role" cannot represent value: "ADMN". Did you mean "ADMIN"?',
            'types.User.fields.name: "name" cannot be null, its type is "String!".',
            'types.Banner.records: Type "Banner" has no ID. Set "key" to the field that identifies it.',
            'mutations.likePst: The schema has no mutation "likePst". Did you mean "likePost"?',
            'failures.0: Type "User" has no field "emal". Did you mean "email"?',
          ]),
        ),
      );
    });
  });
}

Object? _title(MockField field) => '${field.typeName} ${field.id}';
