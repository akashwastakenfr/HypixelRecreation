package net.swofty.type.generic.command.commands;

import net.minestom.server.command.builder.arguments.ArgumentType;
import net.minestom.server.entity.PlayerSkin;
import net.swofty.type.generic.auth.AuthManager;
import net.swofty.type.generic.command.CommandParameters;
import net.swofty.type.generic.command.HypixelCommand;
import net.swofty.type.generic.data.HypixelDataHandler;
import net.swofty.type.generic.data.datapoints.DatapointString;
import net.swofty.type.generic.user.HypixelPlayer;
import net.swofty.type.generic.user.categories.Rank;
import net.swofty.type.generic.utility.ScheduleUtility;

@CommandParameters(labels = "skin",
        description = "Changes your skin",
        usage = "/skin [player|reset|set texture signature]",
        permission = Rank.DEFAULT,
        allowsConsole = false)
public class SkinCommand extends HypixelCommand {

    @Override
    public void registerUsage(MinestomCommand command) {
        var inputArg = ArgumentType.Word("input");
        var actionArg = ArgumentType.Word("action");
        var textureArg = ArgumentType.Word("texture");
        var signatureArg = ArgumentType.Word("signature");

        command.addSyntax((sender, context) -> {
            if (!permissionCheck(sender)) return;
            HypixelPlayer player = (HypixelPlayer) sender;
            String input = context.get(inputArg);

            if (input.equalsIgnoreCase("reset")) {
                PlayerSkin original = AuthManager.originalSkin(player.getUuid());
                if (original == null) {
                    player.sendMessage("<c>You have no saved skin to reset to.");
                    return;
                }
                apply(player, original);
                player.sendMessage("<a>Your skin has been reset.");
                return;
            }

            if (input.equalsIgnoreCase("set")) {
                player.sendMessage("<c>Usage: <e>/skin set [texture] [signature]</e>");
                return;
            }

            player.sendMessage("<f>Fetching skin for <b>{}</b>...", input);
            Thread.startVirtualThread(() -> {
                try {
                    PlayerSkin skin = PlayerSkin.fromUsername(input);
                    if (skin == null || skin.textures() == null || skin.textures().isBlank()) {
                        ScheduleUtility.nextTick(() -> player.sendMessage("<c>Could not find a skin for that player."));
                        return;
                    }
                    ScheduleUtility.nextTick(() -> {
                        apply(player, skin);
                        player.sendMessage("<a>Your skin has been updated to <b>{}</b>'s skin.", input);
                    });
                } catch (Throwable throwable) {
                    ScheduleUtility.nextTick(() -> player.sendMessage("<c>Could not find a skin for that player."));
                }
            });
        }, inputArg);

        command.addSyntax((sender, context) -> {
            if (!permissionCheck(sender)) return;
            HypixelPlayer player = (HypixelPlayer) sender;
            if (!context.get(actionArg).equalsIgnoreCase("set")) {
                player.sendMessage("<c>Usage: <e>/skin [player|reset|set texture signature]");
                return;
            }
            String texture = context.get(textureArg);
            String signature = context.get(signatureArg);
            apply(player, new PlayerSkin(texture, signature.equalsIgnoreCase("none") ? null : signature));
            player.sendMessage("<a>Your skin has been updated.");
        }, actionArg, textureArg, signatureArg);
    }

    private static void apply(HypixelPlayer player, PlayerSkin skin) {
        player.setSkin(skin);
        HypixelDataHandler handler = player.getOptionalDataHandler().orElse(null);
        if (handler == null) return;
        handler.get(HypixelDataHandler.Data.SKIN_TEXTURE, DatapointString.class)
                .setValue(skin.textures() == null ? "null" : skin.textures());
        handler.get(HypixelDataHandler.Data.SKIN_SIGNATURE, DatapointString.class)
                .setValue(skin.signature() == null ? "null" : skin.signature());
    }
}
