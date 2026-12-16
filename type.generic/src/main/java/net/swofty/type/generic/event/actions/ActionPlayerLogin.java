package net.swofty.type.generic.event.actions;

import net.minestom.server.entity.PlayerSkin;
import net.minestom.server.event.player.PlayerChatEvent;
import net.minestom.server.event.player.PlayerDisconnectEvent;
import net.minestom.server.event.player.PlayerMoveEvent;
import net.minestom.server.event.player.PlayerSpawnEvent;
import net.swofty.type.generic.auth.AuthManager;
import net.swofty.type.generic.data.HypixelDataHandler;
import net.swofty.type.generic.data.datapoints.DatapointString;
import net.swofty.type.generic.event.EventNodes;
import net.swofty.type.generic.event.HypixelEventClass;
import net.swofty.type.generic.event.phase.EventPhase;
import net.swofty.type.generic.event.phase.PhasedEvent;
import net.swofty.type.generic.user.HypixelPlayer;
import org.bson.Document;

public class ActionPlayerLogin implements HypixelEventClass {

    @PhasedEvent(node = EventNodes.PLAYER, requireDataLoaded = false, phase = EventPhase.SPAWN, order = -1000)
    public void onSpawn(PlayerSpawnEvent event) {
        if (!event.isFirstSpawn()) return;

        HypixelPlayer player = (HypixelPlayer) event.getPlayer();

        // Offline-mode clients arrive with no skin; upstream data hooks assume a non-null skin.
        if (player.getSkin() == null) {
            player.setSkin(new PlayerSkin("", ""));
        }
        AuthManager.rememberOriginalSkin(player.getUuid(), player.getSkin());
        applySavedSkin(player);

        String ip = AuthManager.currentIp(player);
        Document document = AuthManager.find(player.getUsername());

        if (document != null && ip.equals(document.getString("lastIp"))) {
            AuthManager.authenticate(player.getUuid());
            player.sendMessage("<a>Logged in automatically. Welcome back, <b>{}</b>!", player.getUsername());
        } else if (document == null) {
            player.sendMessage("");
            player.sendMessage("<6><b>HypixelRecreation</b>");
            player.sendMessage("<f>You are not registered yet.");
            player.sendMessage("<f>Use <e>/register password confirm</e> to create an account.");
            player.sendMessage("");
        } else {
            player.sendMessage("");
            player.sendMessage("<6><b>HypixelRecreation</b>");
            player.sendMessage("<f>This account is registered.");
            player.sendMessage("<f>Use <e>/login password</e> to log in.");
            player.sendMessage("");
        }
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

    @PhasedEvent(node = EventNodes.PLAYER, requireDataLoaded = false, phase = EventPhase.GAMEPLAY, order = -200)
    public void onChat(PlayerChatEvent event) {
        if (AuthManager.isAuthenticated(event.getPlayer().getUuid())) return;
        event.setCancelled(true);
        ((HypixelPlayer) event.getPlayer()).sendMessage("<c>Please log in before chatting.");
    }

    @PhasedEvent(node = EventNodes.PLAYER, requireDataLoaded = false, phase = EventPhase.GAMEPLAY)
    public void onMove(PlayerMoveEvent event) {
        if (AuthManager.isAuthenticated(event.getPlayer().getUuid())) return;
        event.setCancelled(true);
    }

    @PhasedEvent(node = EventNodes.PLAYER, requireDataLoaded = false, phase = EventPhase.DISCONNECT)
    public void onDisconnect(PlayerDisconnectEvent event) {
        AuthManager.forget(event.getPlayer().getUuid());
    }
}
