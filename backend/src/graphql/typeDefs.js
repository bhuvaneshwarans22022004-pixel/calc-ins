const typeDefs = `#graphql
  enum MessageType {
    TEXT
    IMAGE
    VIDEO
    INSTA_LINK
  }

  type User {
    id: ID!
    username: String!
    uniqueId: String
    email: String!
    role: String!
    avatarUrl: String
    isOnline: Boolean
    createdAt: String
  }

  type AuthPayload {
    token: String!
    user: User!
  }

  type InstaData {
    url: String
    title: String
    author: String
    thumbnail: String
  }

  type Message {
    id: ID!
    sender: User!
    conversation: ID!
    messageType: MessageType!
    content: String
    mediaUrl: String
    isViewOnce: Boolean
    isViewed: Boolean
    isHidden: Boolean
    hiddenBy: User
    isDeleted: Boolean
    deletedBy: User
    deletedAt: String
    instaData: InstaData
    createdAt: String!
  }

  type Conversation {
    id: ID!
    participants: [User!]!
    status: String
    requestedBy: ID
    lastMessage: Message
    updatedAt: String
  }

  type Query {
    me: User
    users: [User!]!
    findUserByUniqueId(uniqueId: String!): User
    conversations: [Conversation!]!
    chatRequests: [Conversation!]!
    conversation(id: ID!): Conversation
    messages(conversationId: ID!): [Message!]!
    previewInstagram(url: String!): InstaData
    adminConversations: [Conversation!]!
    adminMessages(conversationId: ID!): [Message!]!
  }

  type Mutation {
    register(
      username: String!
      uniqueId: String
      email: String!
      password: String!
      avatarUrl: String
    ): AuthPayload!
    login(email: String!, password: String!): AuthPayload!
    sendChatRequest(uniqueId: String!): Conversation!
    respondChatRequest(conversationId: ID!, accept: Boolean!): Conversation!
    getOrCreateConversation(participantId: ID!): Conversation!
    sendMessage(
      conversationId: ID!
      content: String
      mediaUrl: String
      messageType: MessageType
      isViewOnce: Boolean
    ): Message!
    markMediaViewed(messageId: ID!): Message!
    hideMedia(messageId: ID!): Message!
    unhideMedia(messageId: ID!): Message!
    deleteMessages(conversationId: ID!, messageIds: [ID!], deleteAll: Boolean): [ID!]!
    deleteAccount: Boolean!
  }
`;

module.exports = typeDefs;
