package net.swofty.type.skyblockgeneric.gui.inventories.centauri;

import net.minestom.server.inventory.InventoryType;
import net.minestom.server.item.Material;
import net.swofty.type.generic.gui.v2.Components;
import net.swofty.type.generic.gui.v2.View;
import net.swofty.type.generic.gui.v2.ViewConfiguration;
import net.swofty.type.generic.gui.v2.ViewLayout;
import net.swofty.type.generic.gui.v2.context.ViewContext;
import net.swofty.type.skyblockgeneric.commands.MaxItemCommand;
import net.swofty.type.skyblockgeneric.commands.MaxProfileCommand;
import net.swofty.type.skyblockgeneric.gui.inventories.GUICreative;
import net.swofty.type.skyblockgeneric.user.SkyBlockPlayer;

public final class GUIMaxItem implements View<GUIMaxItem.State> {
    @Override
    public ViewConfiguration<State> configuration() {
        return ViewConfiguration.withString((state, ctx) -> "Item Maximizer", InventoryType.CHEST_3_ROW);
    }

    @Override
    public void layout(ViewLayout<State> layout, State state, ViewContext ctx) {
        Components.fill(layout);
        layout.slot(11, (s, c) -> GUICentauri.item("<a>Max Held Item", Material.DIAMOND_SWORD,
                        "<7>Maxes enchantments, hot potato books,", "<7>gemstones and recombobulates the",
                        "<7>item in your main hand.", " ", "<e>Click to maximize!"),
                (click, c) -> {
                    SkyBlockPlayer player = (SkyBlockPlayer) c.player();
                    int applied = MaxItemCommand.apply(player);
                    player.sendMessage("<a>Maximized your held item ({} upgrades applied).", applied);
                });
        layout.slot(13, (s, c) -> GUICentauri.item("<a>Max Profile", Material.NETHER_STAR,
                        "<7>Maxes collections, skills, SkyBlock level,", "<7>bestiary, fairy souls and HOTM.",
                        "<7>Does not add coins or items.", " ", "<e>Click to maximize!"),
                (click, c) -> {
                    SkyBlockPlayer player = (SkyBlockPlayer) c.player();
                    MaxProfileCommand.apply(player);
                    player.sendMessage("<a>Maxed your profile: collections, skills, SkyBlock level, bestiary, fairy souls and HOTM.");
                });
        layout.slot(15, (s, c) -> GUICentauri.item("<a>Item List", Material.CHEST,
                        "<7>Browse and claim every custom", "<7>SkyBlock item.", " ", "<e>Click to view!"),
                (click, c) -> c.push(new GUICreative(), GUICreative.createInitialState()));
        Components.close(layout, 22);
    }

    public record State() {
    }
}
