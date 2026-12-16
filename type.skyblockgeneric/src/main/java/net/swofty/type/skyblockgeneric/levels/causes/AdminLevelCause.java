package net.swofty.type.skyblockgeneric.levels.causes;

import net.swofty.type.skyblockgeneric.levels.SkyBlockLevelRequirement;
import net.swofty.type.skyblockgeneric.levels.abstr.SkyBlockLevelCauseAbstr;
import net.swofty.type.skyblockgeneric.user.SkyBlockPlayer;

public class AdminLevelCause extends SkyBlockLevelCauseAbstr {
    private final int level;

    public AdminLevelCause(int level) {
        this.level = level;
    }

    @Override
    public double xpReward() {
        SkyBlockLevelRequirement requirement = SkyBlockLevelRequirement.getLevel(level);
        return requirement == null ? 0 : requirement.getExperience();
    }

    @Override
    public boolean shouldDisplayMessage(SkyBlockPlayer player) {
        return false;
    }
}
