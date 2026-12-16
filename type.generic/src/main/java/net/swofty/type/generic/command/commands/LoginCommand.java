package net.swofty.type.generic.command.commands;

import net.minestom.server.command.builder.arguments.ArgumentType;
import net.swofty.type.generic.auth.AuthManager;
import net.swofty.type.generic.command.CommandParameters;
import net.swofty.type.generic.command.HypixelCommand;
import net.swofty.type.generic.user.HypixelPlayer;
import net.swofty.type.generic.user.categories.Rank;
import org.bson.Document;

@CommandParameters(labels = "login l",
        description = "Logs into your account",
        usage = "/login [password]",
        permission = Rank.DEFAULT,
        allowsConsole = false)
public class LoginCommand extends HypixelCommand {

    @Override
    public void registerUsage(MinestomCommand command) {
        var passwordArg = ArgumentType.Word("password");

        command.addSyntax((sender, context) -> {
            if (!permissionCheck(sender)) return;
            HypixelPlayer player = (HypixelPlayer) sender;

            if (AuthManager.isAuthenticated(player.getUuid())) {
                player.sendMessage("<c>You are already logged in.");
                return;
            }

            Document document = AuthManager.find(player.getUsername());
            if (document == null) {
                player.sendMessage("<c>You are not registered. Use <e>/register password confirm</e>.");
                return;
            }

            String password = context.get(passwordArg);
            if (!AuthManager.checkPassword(document, password)) {
                player.sendMessage("<c>Incorrect password.");
                return;
            }

            AuthManager.authenticate(player.getUuid());
            AuthManager.recordLogin(player.getUsername(), AuthManager.currentIp(player));
            player.sendMessage("<a>Successfully logged in! Welcome, <b>{}</b>.", player.getUsername());
        }, passwordArg);
    }
}
