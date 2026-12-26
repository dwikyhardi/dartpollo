import 'package:dartpollo_mock/dartpollo_mock.dart';
import 'package:test/test.dart';

import 'ask.dart';
import 'schema.dart';

void main() {
  final api = MockApi(shopSchema);
  late MockLink mock;

  setUp(() => mock = api.link());

  test('every mutation is recognised or explained', () {
    expect(
      {
        for (final MapEntry(:key, :value) in api.mutationPlans.entries)
          key: value.description,
      },
      {
        'createUser': 'creates User',
        'createPost': 'creates Post',
        'updatePost': 'updates Post',
        'updateViewer': 'updates User in "viewer"',
        'deletePost': 'deletes Post',
        'deleteUser': 'deletes User',
        'addComment': 'creates Comment',
        'likePost':
            'the name does not say whether it creates, updates or deletes',
        'addUserToGroup':
            'the name connects two things, so the change is not clear',
        'deletePosts':
            'it changes several objects at once, which is not supported',
        'sendFeedback':
            'the name does not say whether it creates, updates or deletes',
        'createBanner':
            'the type "Banner" has no ID. Choose a field for it with '
            'types: {Banner: {key: ...}}',
      },
    );
  });

  test('a created object is in lists, relations and lookups', () async {
    final created = await mock.ask('''
      mutation { createPost(clientMutationId: "c1", input: {title: "New", authorId: "User-3"}) {
        post { id title body status author { id } authorId createdAt comments { id } }
        errors { message } success clientMutationId } }
    ''');
    final payload = created['createPost']! as Json;
    expect(payload['errors'], isEmpty);
    expect(payload['success'], isTrue);
    expect(payload['clientMutationId'], 'c1');
    final post = payload['post']! as Json;
    expect(post, {
      'id': 'Post-51',
      'title': 'New',
      'body': null,
      'status': 'DRAFT',
      'author': {'id': 'User-3'},
      'authorId': 'User-3',
      'createdAt': '2026-01-01T00:00:01Z',
      'comments': <Object?>[],
    });
    final data = await mock.ask('''
      { posts(first: 1) { totalCount nodes { title } }
        user(id: "User-3") { posts { totalCount nodes { id } } }
        node(id: "Post-51") { ... on Post { title } } }
    ''');
    expect(data['posts'], {
      'totalCount': 51,
      'nodes': [
        {'title': 'New'},
      ],
    });
    final posts = (data['user']! as Json)['posts']! as Json;
    expect(posts['totalCount'], 6);
    expect((posts['nodes']! as List).first, {'id': 'Post-51'});
    expect(data['node'], {'title': 'New'});
  });

  test('a child of a new object belongs to it', () async {
    await mock.ask('''
      mutation { createPost(input: {title: "New", authorId: "User-1"}) { success } }
    ''');
    final data = await mock.ask('''
      mutation { addComment(postId: "Post-51", text: "Hi") { text post { title comments { text } } } }
    ''');
    expect(data['addComment'], {
      'text': 'Hi',
      'post': {
        'title': 'New',
        'comments': [
          {'text': 'Hi'},
        ],
      },
    });
  });

  test('a nested input changes an object without an ID', () async {
    final data = await mock.ask('''
      mutation { createUser(input: {name: "A", email: "a@example.com",
        address: {street: "Main", city: "Solo"}}) { id phone address { street city postcode } } }
    ''');
    final user = data['createUser']! as Json;
    expect(user['phone'], isNull);
    expect((user['address']! as Json)['city'], 'Solo');
  });

  test('an update keeps the other values', () async {
    final before = await mock.ask('{ post(id: "Post-2") { likes title } }');
    await mock.ask(
      'mutation { updatePost(input: {id: "Post-2", title: "T"}) { id } '
      'updateViewer(name: "Me") { id } }',
    );
    final after = await mock.ask(
      '{ post(id: "Post-2") { likes title updatedAt } viewer { name } }',
    );
    expect(after['post'], {
      'likes': (before['post']! as Json)['likes'],
      'title': 'T',
      'updatedAt': '2026-01-01T00:00:01Z',
    });
    expect(after['viewer'], {'name': 'Me'});
  });

  test('a deleted object is gone', () async {
    final data = await mock.ask('''
      mutation { deletePost(id: "Post-1") { deletedPostId success post { id } }
        deleteUser(id: "User-2") }
    ''');
    expect(data, {
      'deletePost': {
        'deletedPostId': 'Post-1',
        'success': true,
        'post': {'id': 'Post-1'},
      },
      'deleteUser': true,
    });
    final after = await mock.ask('''
      { post(id: "Post-1") { id } posts(first: 99) { totalCount nodes { id author { id } } }
        users { id friends { id } } }
    ''');
    expect(after['post'], isNull);
    expect((after['posts']! as Json)['totalCount'], 49);
    expect('$after', isNot(contains('User-2}')));
    expect(
      await mock.errors(
        'mutation { updatePost(input: {id: "Post-1", title: "T"}) { id } }',
      ),
      ['Post "Post-1" was not found.'],
    );
  });

  test('paging continues after the last item was deleted', () async {
    Future<Json> page(Object? after) async =>
        (await mock.ask(
              r'query ($a: String) { posts(first: 2, after: $a) { '
              'nodes { id } pageInfo { endCursor } } }',
              {'a': after},
            ))['posts']!
            as Json;
    final first = await page(null);
    mock.delete('Post', 'Post-2');
    final next = await page((first['pageInfo']! as Json)['endCursor']);
    expect(next['nodes'], [
      {'id': 'Post-3'},
      {'id': 'Post-4'},
    ]);
  });

  test('unclear mutations answer, and settings make them clear', () async {
    const like = 'mutation { likePost(id: "Post-5") { id status } }';
    const read = '{ post(id: "Post-5") { status } }';
    final before = await mock.ask(read);
    expect((await mock.ask(like))['likePost'], containsPair('id', 'Post-5'));
    expect(await mock.ask(read), before);

    final clear = MockApi(
      shopSchema,
      settings: const MockSettings(
        types: {'Banner': MockType(key: 'text')},
        mutations: {
          'likePost': MockMutation(
            MutationAction.update,
            set: {'status': 'SOLD_OUT'},
          ),
        },
      ),
    ).link();
    await clear.ask(like);
    expect(await clear.ask(read), {
      'post': {'status': 'SOLD_OUT'},
    });
    await clear.ask('mutation { createBanner(text: "Sale") { image } }');
    final banners = (await clear.ask('{ banners { text } }'))['banners'];
    expect((banners! as List).first, {'text': 'Sale'});
  });

  test('without remember the result looks changed, but is not kept', () async {
    final forgetful = MockApi(
      shopSchema,
      settings: const MockSettings(remember: false),
    ).link();
    expect(
      await forgetful.ask('mutation { updateViewer(name: "Me") { name } }'),
      {
        'updateViewer': {'name': 'Me'},
      },
    );
    final viewer = (await forgetful.ask('{ viewer { name } }'))['viewer'];
    expect(viewer, isNot({'name': 'Me'}));
    expect(forgetful.store.changed, isEmpty);
  });

  test('reset and forget bring the generated data back', () async {
    const query = '{ users { id name } }';
    final before = await mock.ask(query);
    mock
      ..update('User', 'User-1', {'name': 'X'})
      ..delete('User', 'User-2');
    expect(mock.create('User', {'name': 'Y'}), 'User-11');
    expect(await mock.ask(query), isNot(before));
    mock.store
      ..forget('User', 'User-1')
      ..forget('User', 'User-2')
      ..forget('User', 'User-11');
    expect(await mock.ask(query), before);
    mock
      ..create('User')
      ..resetData();
    expect(await mock.ask(query), before);
  });

  test('changes can be saved and loaded', () async {
    await mock.ask('''
      mutation { createPost(input: {title: "New", authorId: "User-3"}) { success }
        deletePost(id: "Post-9") { success } updateViewer(name: "Me") { id } }
    ''');
    const query = '''
      { posts(first: 99) { nodes { id title author { id } } } viewer { name } }
    ''';
    final copy = api.link();
    copy.store.load(mock.store.toJson(), api.schema.types.keys.toSet());
    expect(await copy.ask(query), await mock.ask(query));
    expect(copy.create('Post'), mock.create('Post'));
  });

  test('a list of IDs is found by the plural of its name', () async {
    const plurals = {
      'category': 'categories',
      'tag': 'tags',
      'box': 'boxes',
      'status': 'statuses',
      'key': 'keys',
    };
    final api = MockApi('''
      type C { id: ID! }
      type P {
        id: ID! title: String!
        ${[for (final name in plurals.values) '$name: [C!]!'].join(' ')}
      }
      input In {
        title: String!
        ${[for (final name in plurals.keys) '${name}Ids: [ID!]'].join(' ')}
      }
      type Query { p(id: ID!): P }
      type Mutation {
        createP(input: In!): P!
        updateP(id: ID!, input: In!): P!
      }
    ''');
    expect(api.mutationPlans['createP']!.description, 'creates P');
    final mock = api.link();
    for (final field in const ['createP(', 'updateP(id: "P-1", ']) {
      for (final MapEntry(key: name, value: plural) in plurals.entries) {
        final data = await mock.ask(
          'mutation { $field input: {title: "x", ${name}Ids: ["C-2"]}) '
          '{ $plural { id } } }',
        );
        expect((data.values.single! as Json)[plural], [
          {'id': 'C-2'},
        ], reason: '$field $plural');
      }
    }
  });

  test('a new object gets an ID when the rule for it has few values', () async {
    for (final (key, id) in [
      ('currency: String!', null),
      ('code: ID!', 'fixed'),
      ('code: Int!', 7),
      ('code: ID!', const MockValue.oneOf(['a', 'b'])),
    ]) {
      final name = key.split(':').first;
      final mock = MockApi(
        '''
          type Query { all: [Money!]! }
          type Money { $key text: String }
          type Mutation { createMoney(text: String): Money! }
        ''',
        settings: MockSettings(
          types: {
            'Money': MockType(key: name, count: 5, fields: {name: ?id}),
          },
        ),
      ).link();
      for (var i = 0; i < 20; i++) {
        await mock.ask('mutation { createMoney(text: "x") { $name } }');
      }
      expect(mock.ids('Money').toSet(), hasLength(25), reason: '$key $id');
    }
  });

  test('a new object gets a free value of the rule for its ID', () async {
    const codes = ['USD', 'EUR', 'GBP', 'JPY', 'IDR', 'SGD', 'AUD', 'CHF'];
    final mock = MockApi(
      '''
        type Query { all: [Money!]! }
        type Money { code: ID! text: String }
        type Mutation { createMoney(text: String): Money! }
      ''',
      settings: const MockSettings(
        types: {
          'Money': MockType(
            key: 'code',
            count: 3,
            fields: {'code': MockValue.oneOf(codes)},
          ),
        },
      ),
    ).link();
    final start = mock.ids('Money').length;
    for (var i = start; i < codes.length; i++) {
      await mock.ask('mutation { createMoney(text: "x") { code } }');
    }
    expect(mock.ids('Money'), unorderedEquals(codes));
    await mock.ask('mutation { createMoney(text: "x") { code } }');
    expect(mock.ids('Money').toSet(), hasLength(codes.length + 1));
  });

  test('a new object gets the time that the input left out', () async {
    final mock = MockApi('''
      scalar DateTime
      type Query { notes: [Note!]! }
      type Note { id: ID! title: String createdAt: DateTime updatedAt: DateTime }
      input NoteInput { title: String createdAt: DateTime updatedAt: DateTime }
      type Mutation { createNote(input: NoteInput!): Note! }
    ''').link();
    Future<Object?> create(String input) async => (await mock.ask(
      'mutation { createNote(input: {$input}) { title createdAt updatedAt } }',
    ))['createNote'];

    expect(await create(''), {
      'title': null,
      'createdAt': '2026-01-01T00:00:01Z',
      'updatedAt': '2026-01-01T00:00:01Z',
    });
    expect(await create('createdAt: null, updatedAt: "2020-01-01T00:00:00Z"'), {
      'title': null,
      'createdAt': null,
      'updatedAt': '2020-01-01T00:00:00Z',
    });
  });

  test('a mutation can return its result in a list', () async {
    final mock = MockApi('''
      type Query { todos: [Todo!]! }
      type Todo { id: ID! text: String }
      type TodoEdge { node: Todo! cursor: String! }
      type Payload { todoEdges: [TodoEdge!]! }
      type Mutation {
        deleteTodo(id: ID!): [ID!]!
        updateTodo(id: ID!, text: String): [Todo!]!
        createTodo(text: String): Payload!
        addTodo(text: String): [Payload!]!
      }
    ''').link();
    const edges = 'todoEdges { node { id text } }';
    expect(
      await mock.ask('''
        mutation {
          deleteTodo(id: "Todo-1")
          updateTodo(id: "Todo-2", text: "b") { id text }
          createTodo(text: "c") { $edges }
          addTodo(text: "d") { $edges }
        }
      '''),
      {
        'deleteTodo': ['Todo-1'],
        'updateTodo': [
          {'id': 'Todo-2', 'text': 'b'},
        ],
        'createTodo': {
          'todoEdges': [
            {
              'node': {'id': 'Todo-11', 'text': 'c'},
            },
          ],
        },
        'addTodo': [
          {
            'todoEdges': [
              {
                'node': {'id': 'Todo-12', 'text': 'd'},
              },
            ],
          },
        ],
      },
    );
  });
}
