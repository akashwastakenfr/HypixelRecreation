package net.swofty.type.skyblockgeneric.commands;

import net.swofty.type.generic.command.CommandParameters;
import net.swofty.type.generic.command.HypixelCommand;
import net.swofty.type.generic.user.categories.Rank;
import net.swofty.type.skyblockgeneric.gui.inventories.centauri.GUIMaxItem;
import net.swofty.type.skyblockgeneric.user.SkyBlockPlayer;

@CommandParameters(labels = "maxitemmenu mim",
        description = "Opens the item maximizer menu",
        usage = "/maxitemmenu",
        permission = Rank.STAFF,
        allowsConsole = false)
public class MaxItemMenuCommand extends HypixelCommand {
    @Override
    public void registerUsage(MinestomCommand command) {
        command.addSyntax((sender, context) -> {
            if (!permissionCheck(sender)) return;
            SkyBlockPlayer player = (SkyBlockPlayer) sender;
            player.openView(new GUIMaxItem(), new GUIMaxItem.State());
        });
    }
}
