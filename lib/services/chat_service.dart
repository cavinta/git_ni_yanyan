import 'dart:async';
import '../models/chat_models.dart';
import '../models/local_account.dart';
import 'account_repository.dart';

abstract class ChatService {
  Stream<List<Conversation>> get conversationsStream;
  List<Conversation> get conversations;
  LocalAccount? get currentUser;
  AccountRepository? get accountRepository;

  void setCurrentUser(LocalAccount? user);
  void setAccountRepository(AccountRepository repo);
  void clearData();
  
  Future<void> sendMessage(String recipientId, String text, {
    String type = 'text',
    String? userName,
    String? userRole,
  });
  
  void markAsRead(String userId);
  void startConversation(String userId, String userName, String userRole);
  
  // Singleton for simplicity in this mock/local version
  static ChatService _instance = LocalChatService();
  factory ChatService() => _instance;

  static void setCurrentService(ChatService service) {
    _instance = service;
  }
}

class LocalChatService implements ChatService {
  LocalAccount? _currentUser;
  AccountRepository? _accountRepository;

  @override
  LocalAccount? get currentUser => _currentUser;

  @override
  AccountRepository? get accountRepository => _accountRepository;

  @override
  void setAccountRepository(AccountRepository repo) {
    _accountRepository = repo;
  }

  final _conversationsController = StreamController<List<Conversation>>.broadcast();
  
  @override
  Stream<List<Conversation>> get conversationsStream => _conversationsController.stream;

  final Map<String, Conversation> _conversations = {};

  @override
  List<Conversation> get conversations => _conversations.values.toList()
    ..sort((a, b) {
      final aTime = a.lastMessage?.timestamp ?? DateTime(0);
      final bTime = b.lastMessage?.timestamp ?? DateTime(0);
      return bTime.compareTo(aTime);
    });

  @override
  void setCurrentUser(LocalAccount? user) {
    if (_currentUser?.id != user?.id) {
      _currentUser = user;
      _conversations.clear();
      _notify();
    }
  }

  @override
  void clearData() {
    _currentUser = null;
    _conversations.clear();
    _notify();
  }

  @override
  void startConversation(String userId, String userName, String userRole) {
    if (!_conversations.containsKey(userId)) {
      _conversations[userId] = Conversation(
        userId: userId,
        userName: userName,
        userRole: userRole,
        messages: [],
      );
      _notify();
    }
  }

  @override
  Future<void> sendMessage(String recipientId, String text, {
    String type = 'text', 
    String? userName, 
    String? userRole,
  }) async {
    var conversation = _conversations[recipientId];

    if (conversation == null) {
      conversation = Conversation(
        userId: recipientId,
        userName: userName ?? 'User',
        userRole: userRole ?? '',
        messages: [],
      );
    }

    final newMessage = Message(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      senderId: _currentUser?.id ?? 'me',
      recipientId: recipientId,
      text: text,
      timestamp: DateTime.now(),
      type: type,
    );

    final updatedMessages = [newMessage, ...conversation.messages];
    _conversations[recipientId] = Conversation(
      userId: conversation.userId,
      userName: conversation.userName,
      userRole: conversation.userRole,
      messages: updatedMessages,
      unreadCount: conversation.unreadCount,
    );
    
    _notify();
  }

  void receiveMessage(String userId, String text, {String type = 'text', String? userName, String? userRole}) {
    var conversation = _conversations[userId];

    if (conversation == null) {
      conversation = Conversation(
        userId: userId,
        userName: userName ?? 'User',
        userRole: userRole ?? '',
        messages: [],
      );
    }

    final newMessage = Message(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      senderId: userId,
      recipientId: _currentUser?.id ?? 'me',
      text: text,
      timestamp: DateTime.now(),
      type: type,
    );

    final updatedMessages = [newMessage, ...conversation.messages];
    _conversations[userId] = Conversation(
      userId: conversation.userId,
      userName: conversation.userName,
      userRole: conversation.userRole,
      messages: updatedMessages,
      unreadCount: conversation.unreadCount + 1,
    );

    _notify();
  }

  @override
  void markAsRead(String userId) {
    final conversation = _conversations[userId];
    if (conversation == null || conversation.unreadCount == 0) return;

    _conversations[userId] = Conversation(
      userId: conversation.userId,
      userName: conversation.userName,
      userRole: conversation.userRole,
      messages: conversation.messages,
      unreadCount: 0,
    );

    _notify();
  }

  void _notify() {
    if (!_conversationsController.isClosed) {
      _conversationsController.add(conversations);
    }
  }
}
