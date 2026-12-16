package net.swofty.type.skyblockgeneric.commands;

import net.swofty.type.generic.command.CommandParameters;
import net.swofty.type.generic.command.HypixelCommand;
import net.swofty.type.generic.user.categories.Rank;
import net.swofty.type.skyblockgeneric.gui.inventories.centauri.CentauriItemMaximizer;
import net.swofty.type.skyblockgeneric.item.updater.PlayerItemOrigin;
import net.swofty.type.skyblockgeneric.user.SkyBlockPlayer;

import java.util.concurrent.atomic.AtomicInteger;

@CommandParameters(labels = "maxitem",
        description = "Maxes the item in your main hand",
        usage = "/maxitem",
        permission = Rank.STAFF,
        allowsConsole = false)
public class MaxItemCommand extends HypixelCommand {
    @Override
    public void registerUsage(MinestomCommand command) {
        command.addSyntax((sender, context) -> {
            if (!permissionCheck(sender)) return;
            SkyBlockPlayer player = (SkyBlockPlayer) sender;
            int applied = apply(player);
            player.sendMessage("<a>Maximized your held item ({} upgrades applied).", applied);
        });
    }

    public static int apply(SkyBlockPlayer player) {
        AtomicInteger applied = new AtomicInteger();
        player.updateItem(PlayerItemOrigin.MAIN_HAND, item ->
                applied.set(CentauriItemMaximizer.maximize(player, item)));
        return applied.get();
    }
}
