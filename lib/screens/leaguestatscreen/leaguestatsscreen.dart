import 'package:appdemo/screens/leagueplayerscreen/leagueplayerscreen.dart';
import 'package:flutter/material.dart';
import 'package:appdemo/screens/leaguematchscreen/leaguematchscreen.dart';
import 'package:appdemo/screens/leaguepointtable/leaguepointtable.dart';

class LeagueStatsScreen extends StatefulWidget {
  final Map<String, dynamic> tournamentData;
  final String docId;

  const LeagueStatsScreen({
    Key? key,
    required this.tournamentData,
    required this.docId,
  }) : super(key: key);

  @override
  State<LeagueStatsScreen> createState() => _LeagueStatsScreenState();
}

class _LeagueStatsScreenState extends State<LeagueStatsScreen> {
  int selectedTab = 0; // 0 = Match Schedule, 1 = Points Table

  @override
  Widget build(BuildContext context) {
    final tournamentName = widget.tournamentData['name'] ?? 'Tournament';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(
          '$tournamentName Stats',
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
      ? LeagueMatchScreen(docId: widget.docId,tournamentData: widget.tournamentData,)
      : selectedTab == 1
          ? BeautifulPointsTableScreen(tournamentId: widget.docId)
          : LeaguePlayersScreen(tournamentId: widget.docId),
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
        child: Text('Match Schedule'),
        style: ElevatedButton.styleFrom(
          backgroundColor: selectedTab == 0 ? Colors.indigo : Colors.grey.shade200,
          foregroundColor: selectedTab == 0 ? Colors.white : Colors.black,
          elevation: selectedTab == 0 ? 4 : 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          padding: EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    ),
    SizedBox(width: 12),
    Expanded(
      child: ElevatedButton(
        onPressed: () => setState(() => selectedTab = 1),
        child: Text('Points Table'),
        style: ElevatedButton.styleFrom(
          backgroundColor: selectedTab == 1 ? Colors.indigo : Colors.grey.shade200,
          foregroundColor: selectedTab == 1 ? const Color.fromARGB(255, 255, 255, 255) : Colors.black,
          elevation: selectedTab == 1 ? 4 : 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          padding: EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    ),
    SizedBox(width: 12),
    Expanded(
      child: ElevatedButton(
        onPressed: () => setState(() => selectedTab = 2),
        child: Text('Player/Goals'),
        style: ElevatedButton.styleFrom(
          backgroundColor: selectedTab == 2 ? Colors.indigo : Colors.grey.shade200,
          foregroundColor: selectedTab == 2 ? Colors.white : Colors.black,
          elevation: selectedTab == 2 ? 4 : 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          padding: EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    ),
  ],
),
    );
  }
}