#include <spshell>
#include <bot_fill/quota>

#pragma semicolon 1
#pragma newdecls required

public int main()
{
    assert_eq(DesiredBotCount(0, 6), 0);
    assert_eq(DesiredBotCount(1, 6), 5);
    assert_eq(DesiredBotCount(6, 6), 0);
    assert_eq(DesiredBotCount(10, 6), 0);
    return 0;
}
