import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:graphql_flutter/graphql_flutter.dart';

class GraphQLService {
  static GraphQLClient getClient({String? token}) {
    final httpLink = HttpLink(
      dotenv.get('GRAPHQL_URL', fallback: 'https://calc-ins.onrender.com/graphql'),
    );

    Link link = httpLink;
    if (token != null && token.isNotEmpty) {
      final authLink = AuthLink(getToken: () async => 'Bearer $token');
      link = authLink.concat(httpLink);
    }

    return GraphQLClient(
      link: link,
      cache: GraphQLCache(store: InMemoryStore()),
    );
  }

  // Auth Mutations
  static const String registerMutation = r'''
    mutation Register($username: String!, $email: String!, $password: String!) {
      register(username: $username, email: $email, password: $password) {
        token
        user {
          id
          username
          email
          avatarUrl
          isOnline
        }
      }
    }
  ''';

  static const String loginMutation = r'''
    mutation Login($email: String!, $password: String!) {
      login(email: $email, password: $password) {
        token
        user {
          id
          username
          email
          avatarUrl
          isOnline
        }
      }
    }
  ''';

  // Users & Conversations Queries
  static const String getUsersQuery = r'''
    query GetUsers {
      users {
        id
        username
        email
        avatarUrl
        isOnline
      }
    }
  ''';

  static const String getConversationsQuery = r'''
    query GetConversations {
      conversations {
        id
        updatedAt
        participants {
          id
          username
          email
          avatarUrl
          isOnline
        }
        lastMessage {
          id
          content
          mediaUrl
          messageType
          createdAt
          sender {
            id
            username
          }
        }
      }
    }
  ''';

  static const String getOrCreateConversationMutation = r'''
    mutation GetOrCreateConversation($participantId: ID!) {
      getOrCreateConversation(participantId: $participantId) {
        id
        updatedAt
        participants {
          id
          username
          email
          avatarUrl
          isOnline
        }
      }
    }
  ''';

  // Messages Query & Mutation
  static const String getMessagesQuery = r'''
    query GetMessages($conversationId: ID!) {
      messages(conversationId: $conversationId) {
        id
        content
        mediaUrl
        messageType
        createdAt
        sender {
          id
          username
          avatarUrl
        }
        instaData {
          url
          title
          author
          thumbnail
        }
      }
    }
  ''';

  static const String sendMessageMutation = r'''
    mutation SendMessage(
      $conversationId: ID!
      $content: String
      $mediaUrl: String
      $messageType: MessageType
    ) {
      sendMessage(
        conversationId: $conversationId
        content: $content
        mediaUrl: $mediaUrl
        messageType: $messageType
      ) {
        id
        content
        mediaUrl
        messageType
        createdAt
        sender {
          id
          username
          avatarUrl
        }
        instaData {
          url
          title
          author
          thumbnail
        }
      }
    }
  ''';
}
