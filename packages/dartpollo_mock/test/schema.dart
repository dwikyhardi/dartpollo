/// The schema most tests use: a small shop with the usual styles of fields.
const shopSchema = '''
scalar DateTime
scalar Money
scalar Grid

enum Status { DRAFT ACTIVE SOLD_OUT }
enum Role { ADMIN MEMBER }

interface Node { id: ID! }
interface Dated { createdAt: DateTime! }

type User implements Node & Dated {
  id: ID!
  name: String!
  firstName: String
  lastName: String
  email: String!
  phone: String
  avatarUrl: String
  website: String
  role: Role!
  address: Address
  createdAt: DateTime!
  deletedAt: DateTime
  posts(first: Int, after: String): PostConnection!
  friends: [User!]!
}

type Address { street: String! city: String! postcode: String }

type Post implements Node {
  id: ID!
  title: String!
  body: String
  status: Status!
  author: User!
  authorId: ID!
  comments(limit: Int, offset: Int): [Comment!]!
  tags: [String!]!
  price: Float
  total: Money
  likes: Int!
  createdAt: DateTime!
  updatedAt: DateTime
}

type Comment implements Node {
  id: ID!
  text: String!
  post: Post!
  author: User
}

type PostConnection {
  edges: [PostEdge!]!
  nodes: [Post!]!
  pageInfo: PageInfo!
  totalCount: Int!
}
type PostEdge { node: Post! cursor: String! }
type PageInfo {
  hasNextPage: Boolean!
  hasPreviousPage: Boolean!
  startCursor: String
  endCursor: String
}

type UserPage { items: [User!]! total: Int! page: Int! hasMore: Boolean! }

type Category { id: Int! name: String! parent: Category children: [Category!]! }
type Banner { text: String! image: String! }
type Map { cells: Grid }

union SearchResult = User | Post

type Query {
  viewer: User!
  user(id: ID, email: String): User
  users: [User!]!
  userPage(page: Int, pageSize: Int, search: String): UserPage!
  post(id: ID!): Post
  posts(
    first: Int
    after: String
    last: Int
    before: String
    status: Status
    authorId: ID
    filter: PostFilter
  ): PostConnection!
  comments: [Comment!]!
  category(id: Int!): Category
  categories: [Category!]!
  banners: [Banner!]!
  search(text: String!, type: String): [SearchResult!]!
  node(id: ID!): Node
  nodes(ids: [ID!]!): [Node]!
  map: Map
}

input PostFilter { status: StatusFilter likes: IntFilter or: [PostFilter!] }
input StatusFilter { eq: Status in: [Status!] }
input IntFilter { gt: Int lte: Int }

input AddressInput { street: String! city: String! }
input CreateUserInput { name: String! email: String! phone: String address: AddressInput }
input CreatePostInput { title: String! body: String authorId: ID! status: Status = DRAFT }
input UpdatePostInput { id: ID! title: String status: Status }

type CreatePostPayload { post: Post errors: [UserError!]! success: Boolean! clientMutationId: String }
type UserError { message: String! }
type DeletePostPayload { deletedPostId: ID post: Post success: Boolean! }

type Mutation {
  createUser(input: CreateUserInput!): User!
  createPost(input: CreatePostInput!, clientMutationId: String): CreatePostPayload!
  updatePost(input: UpdatePostInput!): Post!
  updateViewer(name: String!): User!
  deletePost(id: ID!): DeletePostPayload!
  deleteUser(id: ID!): Boolean!
  addComment(postId: ID!, text: String!): Comment!
  likePost(id: ID!): Post!
  addUserToGroup(userId: ID!, group: String!): User!
  deletePosts(ids: [ID!]!): Boolean!
  sendFeedback(text: String!): Boolean!
  createBanner(text: String!): Banner!
}

type Subscription { postAdded: Post! }
''';
