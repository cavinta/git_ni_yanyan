import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/chat_models.dart';
import '../../services/chat_service.dart';

class ChatPage extends StatefulWidget {
  final String userId;
  final String userName;

  const ChatPage({
    super.key,
    required this.userId,
    required this.userName,
  });

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  final ChatService _chatService = ChatService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _chatService.markAsRead(widget.userId);
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _messageController.text.trim();
    if (text.isEmpty) {
      _sendLike();
      return;
    }

    _chatService.sendMessage(
      widget.userId,
      text,
      userName: widget.userName,
    );
    _messageController.clear();
    _scrollToBottom();
    _focusNode.requestFocus();
  }

  void _sendLike() {
    _chatService.sendMessage(
      widget.userId,
      '👍',
      type: 'like',
      userName: widget.userName,
    );
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _formatTime(DateTime timestamp) {
    final hour = timestamp.hour > 12 ? timestamp.hour - 12 : (timestamp.hour == 0 ? 12 : timestamp.hour);
    final minute = timestamp.minute.toString().padLeft(2, '0');
    final period = timestamp.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  @override
  Widget build(BuildContext context) {
    const Color chatBgColor = Color(0xFFE8EDE9);
    
    return Scaffold(
      backgroundColor: chatBgColor,
      appBar: AppBar(
        backgroundColor: chatBgColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Color(0xFF1B3D2F),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                widget.userName[0],
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.userName,
                  style: GoogleFonts.manrope(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF152C22),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFF4CAF50),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Online',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        color: const Color(0xFF75877C),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.more_vert, color: Color(0xFF152C22)),
            onPressed: () {},
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<Conversation>>(
              stream: _chatService.conversationsStream,
              builder: (context, snapshot) {
                final conversations = snapshot.data ?? _chatService.conversations;
                final conversation = conversations.firstWhere(
                  (c) => c.userId == widget.userId,
                  orElse: () => Conversation(
                    userId: widget.userId,
                    userName: widget.userName,
                    userRole: '',
                    messages: [],
                  ),
                );
                final messages = conversation.messages;

                // Mark messages as read whenever the stream updates and we are in this conversation
                if (conversation.unreadCount > 0) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _chatService.markAsRead(widget.userId);
                  });
                }

                return ListView.builder(
                  controller: _scrollController,
                  reverse: true,
                  padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10.0),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final msg = messages[index];
                    final isSentByMe = msg.senderId == _chatService.currentUser?.id;
                    final timeStr = _formatTime(msg.timestamp);
                    
                    bool showTime = false;
                    if (index == messages.length - 1) {
                      showTime = true;
                    } else if (_formatTime(messages[index + 1].timestamp) != timeStr) {
                      showTime = true;
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showTime) _buildTimestamp(timeStr),
                        if (msg.type == 'like')
                          _buildLikeMessage(isSentByMe)
                        else
                          _buildMessageBubble(msg.text, isSentByMe),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildLikeMessage(bool isSent) {
    return Align(
      alignment: isSent ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8.0),
        child: Icon(
          Icons.thumb_up_alt_rounded,
          color: const Color(0xFFFBC02D),
          size: 36,
          shadows: [
            Shadow(
              color: Colors.black.withOpacity(0.15),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimestamp(String time) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16.0),
      child: Center(
        child: Text(
          time,
          style: GoogleFonts.inter(
            fontSize: 12,
            color: const Color(0xFF75877C),
          ),
        ),
      ),
    );
  }

  Widget _buildMessageBubble(String text, bool isSent) {
    return Align(
      alignment: isSent ? Alignment.centerRight : Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isSent) ...[
            Container(
              width: 28,
              height: 28,
              margin: const EdgeInsets.only(bottom: 4, right: 8),
              decoration: const BoxDecoration(
                color: Color(0xFF1B3D2F),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                widget.userName[0],
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
          Flexible(
            child: Container(
              margin: EdgeInsets.only(
                top: 4,
                bottom: 4,
                left: isSent ? 64 : 0,
                right: isSent ? 0 : 56,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: isSent ? const Color(0xFF184938) : Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(20),
                  topRight: const Radius.circular(20),
                  bottomLeft: Radius.circular(isSent ? 20 : 4),
                  bottomRight: Radius.circular(isSent ? 4 : 20),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                text,
                style: GoogleFonts.inter(
                  fontSize: 14,
                  color: isSent ? Colors.white : const Color(0xFF152C22),
                  height: 1.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      decoration: const BoxDecoration(
        color: Color(0xFFE8EDE9),
        border: Border(top: BorderSide(color: Color(0xFFDDE4DF))),
      ),
      child: SafeArea(
        child: Row(
          children: [
            const Icon(Icons.attach_file, color: Color(0xFF5E7065), size: 24),
            const SizedBox(width: 12),
            const Icon(Icons.camera_alt_outlined, color: Color(0xFF5E7065), size: 24),
            const SizedBox(width: 12),
            const Icon(Icons.image_outlined, color: Color(0xFF5E7065), size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                decoration: BoxDecoration(
                  color: const Color(0xFFDDE4DF),
                  borderRadius: BorderRadius.circular(24.0),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _messageController,
                  focusNode: _focusNode,
                  onChanged: (val) => setState(() {}),
                  onSubmitted: (_) => _sendMessage(),
                  textInputAction: TextInputAction.send,
                  decoration: InputDecoration(
                    hintText: 'Message',
                    hintStyle: GoogleFonts.inter(
                      color: const Color(0xFF75877C),
                      fontSize: 14,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: _sendMessage,
              icon: Icon(
                _messageController.text.trim().isEmpty 
                    ? Icons.thumb_up_alt_rounded 
                    : Icons.send_rounded,
                color: _messageController.text.trim().isEmpty 
                    ? const Color(0xFFFBC02D) 
                    : const Color(0xFF184938),
                size: 28,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
