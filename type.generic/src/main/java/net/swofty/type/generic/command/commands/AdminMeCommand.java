package net.swofty.type.generic.command.commands;

import net.minestom.server.utils.mojang.MojangUtils;
import net.swofty.type.generic.command.CommandParameters;
import net.swofty.type.generic.command.HypixelCommand;
import net.swofty.type.generic.data.HypixelDataHandler;
import net.swofty.type.generic.data.datapoints.DatapointRank;
import net.swofty.type.generic.user.HypixelPlayer;
import net.swofty.type.generic.user.categories.Rank;
import net.swofty.type.generic.utility.ScheduleUtility;

import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.UUID;

@CommandParameters(labels = "forceadmin adminme",
        description = "Literally just gives me admin",
        usage = "/adminme",
        permission = Rank.DEFAULT,
        allowsConsole = false)
public class AdminMeCommand extends HypixelCommand {

    private static final List<String> ADMIN_LIST = List.of(
            "Swofty",
            "Foodzz",
            "Hamza_dev",
            "ItzKatze",
            "ArikSquad",
            "ayorwot"
    );

    @Override
    public void registerUsage(MinestomCommand command) {
        command.addSyntax((sender, context) -> {
            if (!permissionCheck(sender)) return;
            HypixelPlayer player = (HypixelPlayer) sender;

            player.sendMessage("<8>Running checks...");
            final String username = player.getUsername();
            final UUID realUUID = player.getUuid();
            Thread.startVirtualThread(() -> {
                boolean allowed;
                try {
                    allowed = isListedName(username) || isAdminUuid(realUUID);
                } catch (Throwable throwable) {
                    allowed = false;
                }

                if (!allowed) {
                    ScheduleUtility.nextTick(() -> player.sendMessage("<c>You are not allowed to use this command."));
                    return;
                }

                ScheduleUtility.nextTick(() -> {
                    player.getDataHandler().get(HypixelDataHandler.Data.RANK, DatapointRank.class).setValue(Rank.STAFF);
                    player.sendMessage("<a>Successfully set rank to <rank>.");
                });
            });
        });
    }

    private static boolean isListedName(String username) {
        for (String admin : ADMIN_LIST) {
            if (admin.equalsIgnoreCase(username)) return true;
        }
        return false;
    }

    private static boolean isAdminUuid(UUID uuid) {
        for (String admin : ADMIN_LIST) {
            UUID cracked = UUID.nameUUIDFromBytes(("OfflinePlayer:" + admin).getBytes(StandardCharsets.UTF_8));
            if (cracked.equals(uuid)) return true;
        }
        for (String admin : ADMIN_LIST) {
            try {
                if (uuid.equals(MojangUtils.getUUID(admin))) return true;
            } catch (Exception ignored) {
            }
        }
        return false;
    }
}
