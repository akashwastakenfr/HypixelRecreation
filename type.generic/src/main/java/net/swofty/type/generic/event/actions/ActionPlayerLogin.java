package net.swofty.type.generic.event.actions;

import net.minestom.server.entity.PlayerSkin;
import net.minestom.server.event.player.PlayerSpawnEvent;
import net.swofty.type.generic.auth.AuthManager;
import net.swofty.type.generic.data.HypixelDataHandler;
import net.swofty.type.generic.data.datapoints.DatapointString;
import net.swofty.type.generic.event.EventNodes;
import net.swofty.type.generic.event.HypixelEventClass;
import net.swofty.type.generic.event.phase.EventPhase;
import net.swofty.type.generic.event.phase.PhasedEvent;
import net.swofty.type.generic.user.HypixelPlayer;

public class ActionPlayerLogin implements HypixelEventClass {

    @PhasedEvent(node = EventNodes.PLAYER, requireDataLoaded = false, phase = EventPhase.SPAWN, order = -1000)
    public void onSpawn(PlayerSpawnEvent event) {
        if (!event.isFirstSpawn()) return;

        HypixelPlayer player = (HypixelPlayer) event.getPlayer();
        if (player.getSkin() == null) {
            player.setSkin(new PlayerSkin("", ""));
        }
        AuthManager.rememberOriginalSkin(player.getUuid(), player.getSkin());
        applySavedSkin(player);
    }

    private void applySavedSkin(HypixelPlayer player) {
        HypixelDataHandler handler = player.getOptionalDataHandler().orElse(null);
        if (handler == null) return;

        String texture = handler.get(HypixelDataHandler.Data.SKIN_TEXTURE, DatapointString.class).getValue();
        String signature = handler.get(HypixelDataHandler.Data.SKIN_SIGNATURE, DatapointString.class).getValue();
        if (texture == null || texture.isBlank() || texture.equals("null")) return;

        try {
            player.setSkin(new PlayerSkin(texture,
                    signature == null || signature.equals("null") ? null : signature));
        } catch (Exception ignored) {
        }
    }
}
