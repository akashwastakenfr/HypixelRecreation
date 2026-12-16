package net.swofty.type.skyblockgeneric.commands;

import net.swofty.type.generic.command.CommandParameters;
import net.swofty.type.generic.command.HypixelCommand;
import net.swofty.type.generic.user.categories.Rank;
import net.swofty.type.skyblockgeneric.collection.CollectionCategories;
import net.swofty.type.skyblockgeneric.collection.CollectionCategory;
import net.swofty.type.skyblockgeneric.data.fairysouls.FairySoulCatalog;
import net.swofty.type.skyblockgeneric.entity.mob.BestiaryMob;
import net.swofty.type.skyblockgeneric.entity.mob.MobRegistry;
import net.swofty.type.skyblockgeneric.levels.SkyBlockLevelRequirement;
import net.swofty.type.skyblockgeneric.skill.SkillCategories;
import net.swofty.type.skyblockgeneric.skilltree.HotmService;
import net.swofty.type.skyblockgeneric.skilltree.TreePowder;
import net.swofty.type.skyblockgeneric.user.SkyBlockPlayer;
import net.swofty.type.skyblockgeneric.user.fairysouls.FairySoul;

@CommandParameters(labels = "maxprofile",
        description = "Maxes your SkyBlock profile progress (no coins or items)",
        usage = "/maxprofile",
        permission = Rank.STAFF,
        allowsConsole = false)
public class MaxProfileCommand extends HypixelCommand {
    @Override
    public void registerUsage(MinestomCommand command) {
        command.addSyntax((sender, context) -> {
            if (!permissionCheck(sender)) return;
            SkyBlockPlayer player = (SkyBlockPlayer) sender;
            apply(player);
            player.sendMessage("<a>Maxed your profile: collections, skills, SkyBlock level, bestiary, fairy souls and HOTM.");
        });
    }

    public static void apply(SkyBlockPlayer player) {
        // Collections: last reward requirement of every collection
        for (CollectionCategory category : CollectionCategories.getCategories()) {
            for (CollectionCategory.ItemCollection collection : category.getCollections()) {
                int max = 0;
                for (CollectionCategory.ItemCollectionReward reward : collection.rewards()) {
                    if (reward.requirement() > max) max = reward.requirement();
                }
                if (max > 0) player.getCollection().set(collection.type(), max);
            }
        }

        // Skills: highest level of every skill category
        for (SkillCategories category : SkillCategories.values()) {
            SetSkillLevelCommand.applySkill(player, category, category.asCategory().getHighestLevel());
        }

        // SkyBlock level
        SetSkyBlockLevelCommand.applyLevel(player, SkyBlockLevelRequirement.getMaxLevel());

        // Bestiary
        for (MobRegistry registry : MobRegistry.REGISTERED_MOBS) {
            if (registry.getMobCache() instanceof BestiaryMob mob) {
                player.getBestiaryData().set(mob, 1_000_000);
            }
        }

        // Fairy souls: collect every soul then exchange them all for max stats
        var fairySouls = player.getFairySouls();
        for (FairySoul soul : FairySoulCatalog.getAllSouls()) {
            if (!fairySouls.getAllFairySouls().contains(soul.getId())) {
                fairySouls.addCollectedFairySouls(soul.getId());
            }
        }
        while (!fairySouls.getCollectedFairySouls().isEmpty()) {
            fairySouls.exchange();
        }

        // HOTM: tier 10 + max powders
        var hotm = HotmService.data(player);
        hotm.addExperience(2_000_000L);
        hotm.addPowder(TreePowder.MITHRIL, 100_000_000L);
        hotm.addPowder(TreePowder.GEMSTONE, 100_000_000L);
        hotm.addPowder(TreePowder.GLACITE, 100_000_000L);
    }
}
