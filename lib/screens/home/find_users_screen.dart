import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'chatpage.dart';
import '../../services/chat_service.dart';
import '../../services/account_repository.dart';
import '../../models/local_account.dart';
import '../../models/registration_data.dart';

class FindUsersScreen extends StatefulWidget {
  final AccountRepository accountRepository;

  const FindUsersScreen({super.key, required this.accountRepository});

  @override
  State<FindUsersScreen> createState() => _FindUsersScreenState();
}

class _FindUsersScreenState extends State<FindUsersScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<LocalAccount> _filteredUsers = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _fetchRecentUsers();
  }

  Future<void> _fetchRecentUsers() async {
    setState(() {
      _isLoading = true;
    });
    try {
      final results = await widget.accountRepository.fetchRecentUsers();
      setState(() {
        _filteredUsers = results;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _filterUsers(String query) async {
    if (query.isEmpty) {
      _fetchRecentUsers();
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final results = await widget.accountRepository.searchUsers(query);
      setState(() {
        _filteredUsers = results;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      // Handle error if needed
    }
  }

  String _getRoleString(LocalAccount user) {
    if (user.roles.contains(AccountRole.fitter)) return 'Bicycle Fitter';
    if (user.roles.contains(AccountRole.cyclist)) return 'Cyclist';
    if (user.roles.contains(AccountRole.aspirant)) return 'Aspirant';
    return 'User';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF152C22)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Find Users',
          style: GoogleFonts.manrope(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF152C22),
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(20.0),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              decoration: BoxDecoration(
                color: const Color(0xFFE8EDE9),
                borderRadius: BorderRadius.circular(12.0),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: _filterUsers,
                decoration: InputDecoration(
                  hintText: 'Search by name...',
                  hintStyle: GoogleFonts.inter(
                    color: const Color(0xFF75877C),
                  ),
                  border: InputBorder.none,
                  icon: const Icon(Icons.search, color: Color(0xFF75877C), size: 20),
                ),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _filteredUsers.isEmpty
                    ? Center(
                        child: Text(
                          _searchController.text.isEmpty
                              ? 'Type a name to search'
                              : 'No users found',
                          style: GoogleFonts.inter(color: const Color(0xFF75877C)),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 20.0),
                        itemCount: _filteredUsers.length,
                        separatorBuilder: (context, index) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final user = _filteredUsers[index];
                          final displayName = '${user.firstName} ${user.lastName}';
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(vertical: 8.0),
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFF184938),
                              child: Text(
                                user.firstName.isNotEmpty ? user.firstName[0] : 'U',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                            title: Text(
                              displayName,
                              style: GoogleFonts.manrope(
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF152C22),
                              ),
                            ),
                            subtitle: Text(
                              _getRoleString(user),
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: const Color(0xFF5E7065),
                              ),
                            ),
                            trailing: TextButton(
                              onPressed: () {
                                final chatService = ChatService();
                                chatService.startConversation(
                                  user.id,
                                  displayName,
                                  _getRoleString(user),
                                );
                                Navigator.pushReplacement(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => ChatPage(
                                      userId: user.id,
                                      userName: displayName,
                                    ),
                                  ),
                                );
                              },
                              child: const Text('Add'),
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFF184938),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
