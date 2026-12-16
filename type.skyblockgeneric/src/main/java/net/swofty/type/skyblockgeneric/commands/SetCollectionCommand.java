package net.swofty.type.skyblockgeneric.commands;

import net.minestom.server.command.builder.arguments.ArgumentType;
import net.minestom.server.command.builder.arguments.number.ArgumentInteger;
import net.swofty.commons.skyblock.item.ItemType;
import net.swofty.type.generic.command.CommandParameters;
import net.swofty.type.generic.command.HypixelCommand;
import net.swofty.type.generic.user.categories.Rank;
import net.swofty.type.skyblockgeneric.collection.CollectionCategories;
import net.swofty.type.skyblockgeneric.user.SkyBlockPlayer;

@CommandParameters(labels = "updatecollection setcollection",
        description = "Updates the collection of a player",
        usage = "/setcollection [item_type] [amount]",
        permission = Rank.STAFF,
        allowsConsole = false)
public class SetCollectionCommand extends HypixelCommand {
    @Override
    public void registerUsage(MinestomCommand command) {
        var itemType = ArgumentType.Word("item_type");
        ArgumentInteger amountArgument = new ArgumentInteger("amount");

        command.addSyntax((sender, context) -> {
            if (!permissionCheck(sender)) return;

            SkyBlockPlayer player = (SkyBlockPlayer) sender;
            String raw = context.get(itemType);
            ItemType type = ItemType.get(raw);
            if (type == null) {
                player.sendMessage("<c>Unknown item type: {}", raw);
                return;
            }

            var category = CollectionCategories.getCategory(type);
            if (category == null) {
                player.sendMessage("<c>{} is not part of any collection.", type.getDisplayName());
                return;
            }

            int amount = context.get(amountArgument);
            player.getCollection().set(type, amount);
            player.sendMessage("<a>Updated your <e>{} <a>category for the <c>{} <a>collection to <e>{}<a>.",
                    category.getName(), type.getDisplayName(), amount);
        }, itemType, amountArgument);
    }
}
