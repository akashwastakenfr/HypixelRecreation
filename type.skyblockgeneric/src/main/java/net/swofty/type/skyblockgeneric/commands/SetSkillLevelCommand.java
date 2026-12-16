package net.swofty.type.skyblockgeneric.commands;

import net.minestom.server.command.builder.arguments.ArgumentType;
import net.minestom.server.command.builder.arguments.number.ArgumentInteger;
import net.swofty.type.generic.command.CommandParameters;
import net.swofty.type.generic.command.HypixelCommand;
import net.swofty.type.generic.user.categories.Rank;
import net.swofty.type.skyblockgeneric.skill.SkillCategories;
import net.swofty.type.skyblockgeneric.user.SkyBlockPlayer;

import java.util.Locale;

@CommandParameters(labels = "setskillevel skilllevel",
        description = "Sets one of your skill levels",
        usage = "/setskillevel [skill] [level]",
        permission = Rank.STAFF,
        allowsConsole = false)
public class SetSkillLevelCommand extends HypixelCommand {
    @Override
    public void registerUsage(MinestomCommand command) {
        var skillArgument = ArgumentType.Word("skill");
        ArgumentInteger levelArgument = ArgumentType.Integer("level");

        command.addSyntax((sender, context) -> {
            if (!permissionCheck(sender)) return;

            SkyBlockPlayer player = (SkyBlockPlayer) sender;
            SkillCategories category;
            try {
                category = SkillCategories.valueOf(context.get(skillArgument).toUpperCase(Locale.ROOT));
            } catch (IllegalArgumentException exception) {
                player.sendMessage("<c>Unknown skill: {}. Valid skills: combat, farming, fishing, mining, foraging, enchanting, runecrafting, carpentry, alchemy, taming, hunting.", context.get(skillArgument));
                return;
            }

            int level = context.get(levelArgument);
            int highest = category.asCategory().getHighestLevel();
            if (level < 0 || level > highest) {
                player.sendMessage("<c>Level must be between 0 and {}.", highest);
                return;
            }

            applySkill(player, category, level);
            player.sendMessage("<a>Set your <e>{}<a> skill to level <e>{}<a>.", category, level);
        }, skillArgument, levelArgument);
    }

    public static void applySkill(SkyBlockPlayer player, SkillCategories category, int level) {
        double xp = 0;
        for (int i = 1; i <= level; i++) {
            xp += category.asCategory().getReward(i).requirement();
        }
        player.getSkills().setRaw(player, category, xp);
    }
}
