import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:http/http.dart' as http;

class _TimeoutHttpClient extends http.BaseClient {
  static const Duration _timeout = Duration(seconds: 60);
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _inner.send(request).timeout(_timeout);
  }

  @override
  void close() {
    _inner.close();
  }
}

class GraphQLService {
  static Future<void> warmUpServer() async {
    try {
      final baseUrl = dotenv.get('API_BASE_URL', fallback: 'https://calc-ins.onrender.com');
      await http.get(Uri.parse('$baseUrl/health')).timeout(const Duration(seconds: 60));
    } catch (_) {
      // Best-effort wake-up ping
    }
  }

  static GraphQLClient getClient({String? token}) {
    final httpLink = HttpLink(
      dotenv.get('GRAPHQL_URL', fallback: 'https://calc-ins.onrender.com/graphql'),
      httpClient: _TimeoutHttpClient(),
    );

    Link link = httpLink;
    if (token != null && token.isNotEmpty) {
      final authLink = AuthLink(getToken: () async => 'Bearer $token');
      link = authLink.concat(httpLink);
    }

    return GraphQLClient(
      link: link,
      cache: GraphQLCache(store: InMemoryStore()),
      // Disable QueryManager's internal 5s Stream.timeout (which causes
      // "Bad state: Future already completed" when slow responses arrive).
      // HTTP-level 60s timeout is handled safely by _TimeoutHttpClient.
      queryRequestTimeout: null,
    );
  }

  // Auth Mutations
  static const String registerMutation = r'''
    mutation Register($username: String!, $uniqueId: String, $email: String!, $password: String!) {
      register(username: $username, uniqueId: $uniqueId, email: $email, password: $password) {
        token
        user {
          id
          username
          uniqueId
          email
          role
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
          uniqueId
          email
          role
          avatarUrl
          isOnline
        }
      }
    }
  ''';

  // Current User Query
  static const String meQuery = r'''
    query Me {
      me {
        id
        username
        uniqueId
        email
        role
        avatarUrl
        isOnline
      }
    }
  ''';

  // Exact User ID lookup & Chat Requests
  static const String findUserByUniqueIdQuery = r'''
    query FindUserByUniqueId($uniqueId: String!) {
      findUserByUniqueId(uniqueId: $uniqueId) {
        id
        username
        uniqueId
        email
        role
        avatarUrl
        isOnline
      }
    }
  ''';

  static const String getChatRequestsQuery = r'''
    query GetChatRequests {
      chatRequests {
        id
        status
        requestedBy
        updatedAt
        participants {
          id
          username
          uniqueId
          email
          role
          avatarUrl
          isOnline
        }
      }
    }
  ''';

  static const String sendChatRequestMutation = r'''
    mutation SendChatRequest($uniqueId: String!) {
      sendChatRequest(uniqueId: $uniqueId) {
        id
        status
        requestedBy
        updatedAt
        participants {
          id
          username
          uniqueId
          email
          role
          avatarUrl
          isOnline
        }
      }
    }
  ''';

  static const String respondChatRequestMutation = r'''
    mutation RespondChatRequest($conversationId: ID!, $accept: Boolean!) {
      respondChatRequest(conversationId: $conversationId, accept: $accept) {
        id
        status
        requestedBy
        updatedAt
        participants {
          id
          username
          uniqueId
          email
          role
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
        uniqueId
        email
        role
        avatarUrl
        isOnline
      }
    }
  ''';

  static const String getConversationsQuery = r'''
    query GetConversations {
      conversations {
        id
        status
        requestedBy
        updatedAt
        participants {
          id
          username
          uniqueId
          email
          role
          avatarUrl
          isOnline
        }
        lastMessage {
          id
          content
          mediaUrl
          messageType
          isViewOnce
          isViewed
          isHidden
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

  // Messages Query & Mutations
  static const String getMessagesQuery = r'''
    query GetMessages($conversationId: ID!) {
      messages(conversationId: $conversationId) {
        id
        conversation
        content
        mediaUrl
        messageType
        isViewOnce
        isViewed
        isHidden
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
      $isViewOnce: Boolean
    ) {
      sendMessage(
        conversationId: $conversationId
        content: $content
        mediaUrl: $mediaUrl
        messageType: $messageType
        isViewOnce: $isViewOnce
      ) {
        id
        conversation
        content
        mediaUrl
        messageType
        isViewOnce
        isViewed
        isHidden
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

  static const String markMediaViewedMutation = r'''
    mutation MarkMediaViewed($messageId: ID!) {
      markMediaViewed(messageId: $messageId) {
        id
        conversation
        content
        mediaUrl
        messageType
        isViewOnce
        isViewed
        isHidden
        createdAt
        sender {
          id
          username
          avatarUrl
        }
      }
    }
  ''';

  static const String hideMediaMutation = r'''
    mutation HideMedia($messageId: ID!) {
      hideMedia(messageId: $messageId) {
        id
        conversation
        content
        mediaUrl
        messageType
        isViewOnce
        isViewed
        isHidden
        createdAt
        sender {
          id
          username
          avatarUrl
        }
      }
    }
  ''';

  static const String unhideMediaMutation = r'''
    mutation UnhideMedia($messageId: ID!) {
      unhideMedia(messageId: $messageId) {
        id
        conversation
        content
        mediaUrl
        messageType
        isViewOnce
        isViewed
        isHidden
        createdAt
        sender {
          id
          username
          avatarUrl
        }
      }
    }
  ''';

  static const String deleteMessagesMutation = r'''
    mutation DeleteMessages($conversationId: ID!, $messageIds: [ID!], $deleteAll: Boolean) {
      deleteMessages(conversationId: $conversationId, messageIds: $messageIds, deleteAll: $deleteAll)
    }
  ''';

  static const String deleteAccountMutation = r'''
    mutation DeleteAccount {
      deleteAccount
    }
  ''';

  // Admin Audit Queries
  static const String adminConversationsQuery = r'''
    query AdminConversations {
      adminConversations {
        id
        updatedAt
        participants {
          id
          username
          email
          role
          avatarUrl
          isOnline
        }
        lastMessage {
          id
          content
          mediaUrl
          messageType
          isViewOnce
          isViewed
          isHidden
          isDeleted
          createdAt
          sender {
            id
            username
          }
          hiddenBy {
            id
            username
          }
          deletedBy {
            id
            username
          }
        }
      }
    }
  ''';

  static const String adminMessagesQuery = r'''
    query AdminMessages($conversationId: ID!) {
      adminMessages(conversationId: $conversationId) {
        id
        conversation
        content
        mediaUrl
        messageType
        isViewOnce
        isViewed
        isHidden
        isDeleted
        createdAt
        sender {
          id
          username
          email
          avatarUrl
        }
        hiddenBy {
          id
          username
        }
        deletedBy {
          id
          username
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
