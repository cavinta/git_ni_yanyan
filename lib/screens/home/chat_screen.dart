import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/chat_models.dart';
import '../../services/chat_service.dart';
import '../../widgets/home/landing_sidebar.dart';
import 'chatpage.dart';
import 'find_users_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final ChatService _chatService = ChatService();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'All';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9F6),
      body: Column(
        children: [
          _buildHeader(),
          _buildSearchBar(),
          _buildCategories(),
          Expanded(
            child: StreamBuilder<List<Conversation>>(
              stream: _chatService.conversationsStream,
              initialData: _chatService.conversations,
              builder: (context, snapshot) {
                var conversations = snapshot.data ?? [];
                
                // Filter by category
                if (_selectedCategory == 'Unread') {
                  conversations = conversations.where((c) => c.unreadCount > 0).toList();
                }
                
                // Filter by search query
                if (_searchQuery.isNotEmpty) {
                  conversations = conversations.where((c) {
                    final nameMatch = c.userName
                        .toLowerCase()
                        .contains(_searchQuery.toLowerCase());
                    final msgMatch = c.lastMessage?.text
                            .toLowerCase()
                            .contains(_searchQuery.toLowerCase()) ??
                        false;
                    return nameMatch || msgMatch;
                  }).toList();
                }
                
                if (conversations.isEmpty) {
                  return _buildEmptyState(isSearch: _searchQuery.isNotEmpty);
                }
                return ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: conversations.length,
                  separatorBuilder: (context, index) => const Divider(
                    height: 1,
                    indent: 80,
                    endIndent: 20,
                    color: Color(0xFFEEF5EF),
                  ),
                  itemBuilder: (context, index) {
                    return _buildChatItem(context, conversations[index]);
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: _buildFAB(context),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: _buildBottomNavBar(),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20.0, 40.0, 20.0, 8.0),
      child: Row(
        children: [
          Text(
            'Chats',
            style: GoogleFonts.manrope(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF152C22),
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState({bool isSearch = false}) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(isSearch ? Icons.search_off_rounded : Icons.chat_bubble_outline_rounded,
              size: 64, color: const Color(0xFFDDE4DF)),
          const SizedBox(height: 16),
          Text(
            isSearch ? 'No matches found' : 'No conversations yet',
            style: GoogleFonts.inter(
              color: const Color(0xFF75877C),
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isSearch ? 'Try a different search term' : 'Tap + to start a new chat',
            style: GoogleFonts.inter(
              color: const Color(0xFF5E7065),
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatItem(BuildContext context, Conversation conversation) {
    final lastMsg = conversation.lastMessage;
    // ... same logic ...
    String timeStr = '';
    if (lastMsg != null) {
      final now = DateTime.now();
      final diff = now.difference(lastMsg.timestamp);
      if (diff.inDays > 0) {
        timeStr = '${diff.inDays}d ago';
      } else {
        final hour = lastMsg.timestamp.hour > 12
            ? lastMsg.timestamp.hour - 12
            : (lastMsg.timestamp.hour == 0 ? 12 : lastMsg.timestamp.hour);
        final min = lastMsg.timestamp.minute.toString().padLeft(2, '0');
        final period = lastMsg.timestamp.hour >= 12 ? 'pm' : 'am';
        timeStr = '$hour:$min $period';
      }
    }

    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ChatPage(
              userId: conversation.userId,
              userName: conversation.userName,
            ),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10.0),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(
                color: Color(0xFF1B3D2F),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                conversation.userName[0],
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    conversation.userName,
                    style: GoogleFonts.manrope(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF152C22),
                    ),
                  ),
                  Text(
                    lastMsg?.text ?? 'Start a conversation',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: const Color(0xFF5E7065),
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  timeStr,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: const Color(0xFF75877C),
                  ),
                ),
                if (conversation.unreadCount > 0) ...[
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: const BoxDecoration(
                      color: Color(0xFF184938),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${conversation.unreadCount}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFE8EDE9),
          borderRadius: BorderRadius.circular(12.0),
        ),
        child: TextField(
          controller: _searchController,
          onChanged: (value) {
            setState(() {
              _searchQuery = value;
            });
          },
          decoration: InputDecoration(
            hintText: 'Search',
            hintStyle: GoogleFonts.inter(
              color: const Color(0xFF75877C),
            ),
            border: InputBorder.none,
            prefixIcon: const Icon(Icons.search, color: Color(0xFF75877C), size: 20),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear, color: Color(0xFF75877C), size: 20),
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _searchQuery = '';
                      });
                    },
                  )
                : null,
          ),
        ),
      ),
    );
  }

  Widget _buildCategories() {
    final categories = ['All', 'Unread', 'Community', 'Group'];
    return Container(
      height: 40,
      margin: const EdgeInsets.symmetric(vertical: 12.0),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20.0),
        itemCount: categories.length,
        itemBuilder: (context, index) {
          final isSelected = categories[index] == _selectedCategory;
          return GestureDetector(
            onTap: () {
              setState(() {
                _selectedCategory = categories[index];
              });
            },
            child: Container(
              margin: const EdgeInsets.only(right: 8.0),
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFF184938) : const Color(0xFFE8EDE9),
                borderRadius: BorderRadius.circular(8.0),
              ),
              alignment: Alignment.center,
              child: Text(
                categories[index],
                style: GoogleFonts.inter(
                  color: isSelected ? Colors.white : const Color(0xFF5E7065),
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  fontSize: 14,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFAB(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: FloatingActionButton(
        onPressed: () {
          final accountRepo = _chatService.accountRepository;
          if (accountRepo != null) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => FindUsersScreen(accountRepository: accountRepo),
              ),
            );
          }
        },
        backgroundColor: const Color(0xFF184938),
        shape: const CircleBorder(),
        elevation: 3,
        child: const Icon(Icons.add, color: Colors.white, size: 20),
      ),
    );
  }

  Widget _buildBottomNavBar() {
    return Container(
      height: 56,
      decoration: const BoxDecoration(
        color: Color(0xFFE8EDE9),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(16),
          topRight: Radius.circular(16),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          const Icon(Icons.chat_bubble_rounded, color: Color(0xFF184938), size: 22),
          const Icon(Icons.person_outline_rounded, color: Color(0xFF5E7065), size: 22),
          const SizedBox(width: 40), // Space for FAB
          const Icon(Icons.notifications_none_rounded, color: Color(0xFF5E7065), size: 22),
          const Icon(Icons.tune_rounded, color: Color(0xFF5E7065), size: 22),
        ],
      ),
    );
  }
}
