package net.swofty.type.skyblockgeneric.commands;

import net.minestom.server.command.builder.arguments.ArgumentType;
import net.minestom.server.command.builder.arguments.number.ArgumentInteger;
import net.swofty.type.generic.command.CommandParameters;
import net.swofty.type.generic.command.HypixelCommand;
import net.swofty.type.generic.user.categories.Rank;
import net.swofty.type.skyblockgeneric.levels.SkyBlockLevelCause;
import net.swofty.type.skyblockgeneric.levels.SkyBlockLevelRequirement;
import net.swofty.type.skyblockgeneric.event.actions.player.ActionAddSkyBlockXPToNametag;
import net.swofty.type.skyblockgeneric.levels.abstr.SkyBlockLevelCauseAbstr;
import net.swofty.type.skyblockgeneric.user.SkyBlockPlayer;

@CommandParameters(labels = "setskyblocklevel sblevel",
        description = "Sets your SkyBlock level",
        usage = "/setskyblocklevel [level]",
        permission = Rank.STAFF,
        allowsConsole = false)
public class SetSkyBlockLevelCommand extends HypixelCommand {
    @Override
    public void registerUsage(MinestomCommand command) {
        ArgumentInteger levelArgument = ArgumentType.Integer("level");

        command.addSyntax((sender, context) -> {
            if (!permissionCheck(sender)) return;

            SkyBlockPlayer player = (SkyBlockPlayer) sender;
            int level = context.get(levelArgument);
            if (level < 0 || SkyBlockLevelRequirement.getLevel(level) == null) {
                player.sendMessage("<c>Unknown SkyBlock level: {}", level);
                return;
            }

            if (!applyLevel(player, level)) {
                player.sendMessage("<c>Failed to set SkyBlock level.");
                return;
            }
            player.sendMessage("<a>Set your SkyBlock level to <e>{}<a>.", level);
        }, levelArgument);
    }

    public static boolean applyLevel(SkyBlockPlayer player, int level) {
        SkyBlockLevelCauseAbstr cause = SkyBlockLevelCause.getCause("admin-level-" + level);
        if (cause == null) return false;

        var experience = player.getSkyBlockExperience();
        experience.getCompletedExperienceCauses().clear();
        // Register the level-up causes so level rewards/emblems treat the levels as earned.
        for (int i = 1; i <= level; i++) {
            SkyBlockLevelCauseAbstr levelCause = SkyBlockLevelCause.getLevelCause(i);
            if (levelCause != null) experience.getCompletedExperienceCauses().add(levelCause);
        }
        experience.addExperience(cause);
        ActionAddSkyBlockXPToNametag.updatePlayerNametag(player);
        return true;
    }
}
