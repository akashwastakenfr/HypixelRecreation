package net.swofty.type.skyblockgeneric.commands;

import net.minestom.server.command.builder.arguments.ArgumentType;
import net.minestom.server.command.builder.arguments.number.ArgumentInteger;
import net.swofty.type.generic.command.CommandParameters;
import net.swofty.type.generic.command.HypixelCommand;
import net.swofty.type.generic.user.categories.Rank;
import net.swofty.type.skyblockgeneric.entity.mob.BestiaryMob;
import net.swofty.type.skyblockgeneric.entity.mob.MobRegistry;
import net.swofty.type.skyblockgeneric.user.SkyBlockPlayer;

@CommandParameters(labels = "updatebestiary setbestiary",
        description = "Updates the bestiary of a player",
        usage = "/setbestiary [mob] [amount]",
        permission = Rank.STAFF,
        allowsConsole = false)
public class SetBestiaryCommand extends HypixelCommand {
    @Override
    public void registerUsage(MinestomCommand command) {
        var mobArgument = ArgumentType.Word("mob");
        ArgumentInteger amountArgument = new ArgumentInteger("amount");

        command.addSyntax((sender, context) -> {
            if (!permissionCheck(sender)) return;

            SkyBlockPlayer player = (SkyBlockPlayer) sender;
            String mobId = context.get(mobArgument);
            BestiaryMob mob = findMob(mobId);

            if (mob == null) {
                player.sendMessage("<c>Unknown mob: {}. Use the mob id, e.g. ZOMBIE.", mobId);
                return;
            }

            int amount = context.get(amountArgument);
            player.getBestiaryData().set(mob, amount);

            player.sendMessage("<a>Set bestiary kills for <e>{}<a> to <e>{}<a>.", mob.getDisplayName(), amount);
        }, mobArgument, amountArgument);
    }

    private static BestiaryMob findMob(String id) {
        BestiaryMob exact = MobRegistry.getMobById(id);
        if (exact != null) return exact;
        for (MobRegistry registry : MobRegistry.REGISTERED_MOBS) {
            if (registry.getMobCache() instanceof BestiaryMob mob
                    && mob.getMobID() != null
                    && mob.getMobID().equalsIgnoreCase(id)) {
                return mob;
            }
        }
        return null;
    }
}
