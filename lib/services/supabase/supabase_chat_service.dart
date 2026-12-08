import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/chat_models.dart';
import '../../models/local_account.dart';
import '../../models/registration_data.dart';
import '../chat_service.dart';
import '../account_repository.dart';
import 'supabase_account_repository.dart';

class SupabaseChatService implements ChatService {
  final SupabaseClient client;
  LocalAccount? _currentUser;
  AccountRepository? _accountRepository;

  SupabaseChatService({required this.client, AccountRepository? accountRepository}) 
      : _accountRepository = accountRepository;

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

  RealtimeChannel? _messagesChannel;
  final Map<String, Conversation> _conversations = {};
  final Map<String, LocalAccount> _userCache = {};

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
      _userCache.clear();
      
      _messagesChannel?.unsubscribe();
      if (user != null) {
        _subscribeToMessages(user.id);
        _fetchInitialConversations(user.id);
      } else {
        _notify();
      }
    }
  }

  @override
  void clearData() {
    _currentUser = null;
    _conversations.clear();
    _userCache.clear();
    _messagesChannel?.unsubscribe();
    _messagesChannel = null;
    _notify();
  }

  void _subscribeToMessages(String userId) {
    // Listen to all inserts in the messages table. 
    // RLS in Supabase should ideally handle the security, 
    // but we filter locally to be sure we only process relevant messages.
    _messagesChannel = client
        .channel('public:messages:all')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (payload) async {
            final newMessage = Message.fromJson(payload.newRecord);
            if (newMessage.senderId == userId || newMessage.recipientId == userId) {
              await _handleIncomingMessage(newMessage);
            }
          },
        )
        .subscribe();
  }

  Future<void> _fetchInitialConversations(String userId) async {
    try {
      final response = await client
          .from('messages')
          .select()
          .or('sender_id.eq.$userId,recipient_id.eq.$userId')
          .order('created_at', ascending: false);

      final messages = (response as List).map((m) => Message.fromJson(m)).toList();
      
      for (final msg in messages) {
        final otherUserId = msg.senderId == userId ? msg.recipientId : msg.senderId;
        
        if (!_conversations.containsKey(otherUserId)) {
          final otherUser = await _getOrFetchUser(otherUserId);
          _conversations[otherUserId] = Conversation(
            userId: otherUserId,
            userName: otherUser != null ? '${otherUser.firstName} ${otherUser.lastName}' : 'User',
            userRole: _getRoleString(otherUser),
            messages: [],
          );
        }
        
        final conv = _conversations[otherUserId]!;
        // Avoid duplicates if realtime picked it up already
        if (!conv.messages.any((m) => m.id == msg.id)) {
          final updatedMessages = [...conv.messages, msg]..sort((a, b) => b.timestamp.compareTo(a.timestamp));
          _conversations[otherUserId] = Conversation(
            userId: conv.userId,
            userName: conv.userName,
            userRole: conv.userRole,
            messages: updatedMessages,
            unreadCount: conv.unreadCount,
          );
        }
      }
      
      _notify();
    } catch (e) {
      // Quietly handle errors or log them
    }
  }

  Future<void> _handleIncomingMessage(Message msg) async {
    final myId = _currentUser?.id;
    if (myId == null) return;
    
    final otherUserId = msg.senderId == myId ? msg.recipientId : msg.senderId;

    if (!_conversations.containsKey(otherUserId)) {
      final otherUser = await _getOrFetchUser(otherUserId);
      _conversations[otherUserId] = Conversation(
        userId: otherUserId,
        userName: otherUser != null ? '${otherUser.firstName} ${otherUser.lastName}' : 'User',
        userRole: _getRoleString(otherUser),
        messages: [],
      );
    }

    final conv = _conversations[otherUserId]!;
    
    // Check if already present
    if (conv.messages.any((m) => m.id == msg.id)) return;

    final updatedMessages = [msg, ...conv.messages]..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    
    _conversations[otherUserId] = Conversation(
      userId: conv.userId,
      userName: conv.userName,
      userRole: conv.userRole,
      messages: updatedMessages,
      unreadCount: msg.senderId == myId ? conv.unreadCount : conv.unreadCount + 1,
    );
    
    _notify();
  }

  Future<LocalAccount?> _getOrFetchUser(String userId) async {
    if (_userCache.containsKey(userId)) return _userCache[userId];
    
    try {
      final profile = await client
          .from('profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();

      if (profile == null) return null;
      
      final account = SupabaseAccountRepository.hydrateAccountFromRows(
        profile: profile,
        roleRows: [], // Minimal hydration for UI display
      );
      
      _userCache[userId] = account;
      return account;
    } catch (e) {
      return null;
    }
  }

  String _getRoleString(LocalAccount? user) {
    if (user == null) return '';
    if (user.roles.contains(AccountRole.fitter)) return 'Bicycle Fitter';
    if (user.roles.contains(AccountRole.cyclist)) return 'Cyclist';
    if (user.roles.contains(AccountRole.aspirant)) return 'Aspirant';
    return '';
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
    final myId = _currentUser?.id;
    if (myId == null) return;

    final msgData = {
      'sender_id': myId,
      'recipient_id': recipientId,
      'content': text,
      'type': type,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };

    try {
      // Optimistic update handled by Realtime stream if we configure it to pick up our own inserts,
      // but here we insert and wait for the response to add it to local state immediately for responsiveness.
      final response = await client.from('messages').insert(msgData).select().single();
      final sentMsg = Message.fromJson(response);
      
      await _handleIncomingMessage(sentMsg);
    } catch (e) {
      // Handle send failure (e.g., show a snackbar)
    }
  }

  @override
  void markAsRead(String userId) {
    final conv = _conversations[userId];
    if (conv == null || conv.unreadCount == 0) return;

    _conversations[userId] = Conversation(
      userId: conv.userId,
      userName: conv.userName,
      userRole: conv.userRole,
      messages: conv.messages,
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
