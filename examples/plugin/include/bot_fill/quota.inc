#if defined _bot_fill_quota_included
  #endinput
#endif
#define _bot_fill_quota_included

// Returns how many bots to spawn, keeping empty servers at zero so bots do
// not cycle through maps on their own.
stock int DesiredBotCount(int humans, int minPlayers)
{
    if (humans <= 0)
        return 0;

    int needed = minPlayers - humans;
    return needed > 0 ? needed : 0;
}
