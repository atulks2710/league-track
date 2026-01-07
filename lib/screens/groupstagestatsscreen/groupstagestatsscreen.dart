import 'package:appdemo/screens/groupplayerscreen/groupplayerscreen.dart';
import 'package:flutter/material.dart';
import 'package:appdemo/screens/groupmatchscreen/groupmatchscreen.dart';
import 'package:appdemo/screens/grouptablescreen/grouptablescreen.dart';

class GroupStageStatsScreen extends StatefulWidget {
  final Map<String, dynamic> tournamentData;
  final String docId;

  const GroupStageStatsScreen({
    Key? key,
    required this.tournamentData,
    required this.docId,
  }) : super(key: key);

  @override
  State<GroupStageStatsScreen> createState() => _GroupStageStatsScreenState();
}

class _GroupStageStatsScreenState extends State<GroupStageStatsScreen> {
  int selectedTab = 0; // 0 = Matches, 1 = Table, 2 = Players

  @override
  Widget build(BuildContext context) {
    final tournamentName = widget.tournamentData['name'] ?? 'Tournament';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(
          '$tournamentName Group Stage',
          style: TextStyle(color: Colors.indigo),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
      ),
      body: Column(
        children: [
          SizedBox(height: 16),
          _buildTabButtons(),
          SizedBox(height: 16),
          Expanded(
  child: selectedTab == 0
    ? GroupMatchScreen(
        docId: widget.docId,
        tournamentData: widget.tournamentData,
      )

                : selectedTab == 1
                    ? GroupTableScreen(docId: widget.docId)
                    : GroupPlayersScreen(docId: widget.docId),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButtons() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          Expanded(
            child: ElevatedButton(
              onPressed: () => setState(() => selectedTab = 0),
              child: Text('Matches'),
              style: ElevatedButton.styleFrom(
                backgroundColor: selectedTab == 0
                    ? Colors.indigo
                    : Colors.grey.shade200,
                foregroundColor:
                    selectedTab == 0 ? Colors.white : Colors.black,
                elevation: selectedTab == 0 ? 4 : 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30)),
                padding: EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              onPressed: () => setState(() => selectedTab = 1),
              child: Text('Table'),
              style: ElevatedButton.styleFrom(
                backgroundColor: selectedTab == 1
                    ? Colors.indigo
                    : Colors.grey.shade200,
                foregroundColor:
                    selectedTab == 1 ? Colors.white : Colors.black,
                elevation: selectedTab == 1 ? 4 : 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30)),
                padding: EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              onPressed: () => setState(() => selectedTab = 2),
              child: Text('Players'),
              style: ElevatedButton.styleFrom(
                backgroundColor: selectedTab == 2
                    ? Colors.indigo
                    : Colors.grey.shade200,
                foregroundColor:
                    selectedTab == 2 ? Colors.white : Colors.black,
                elevation: selectedTab == 2 ? 4 : 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30)),
                padding: EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}