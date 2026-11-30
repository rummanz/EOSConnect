using GLib;
using Gtk;

namespace EOSConnectPanel {

    public class DeviceIndicator : Wingpanel.Indicator {

        private const string APP_ID = "com.github.gyan000.eos-connect";
        private const string SETTINGS_ID = "com.github.gyan000.eos-connect";
        private const string CONTROL_PATH = "/com/github/gyan000/eosconnect/indicator";
        private const string CONTROL_INTERFACE = "com.github.gyan000.eosconnect.Indicator";

        private GLib.Settings settings;
        private GLib.DBusConnection? bus;
        private Gtk.Box display_widget;
        private Gtk.Image display_icon;
        private Gtk.Box content;
        private bool backend_start_requested = false;

        private delegate void ActionCallback (bool success);

        public DeviceIndicator () {
            Object (code_name: "eos-connect");
        }

        construct {
            settings = new GLib.Settings (SETTINGS_ID);

            display_icon = new Gtk.Image.from_icon_name ("phone-symbolic", Gtk.IconSize.MENU);
            display_widget = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            display_widget.pack_start (display_icon, false, false, 0);

            content = new Gtk.Box (Gtk.Orientation.VERTICAL, 6);
            content.margin = 8;
            content.width_request = 300;

            settings.changed.connect ((key) => {
                if (key == "indicator-devices" || key == "indicator-device-id") {
                    refresh ();
                }
            });

            try {
                bus = Bus.get_sync (BusType.SESSION);
            } catch (Error e) {
                warning ("Unable to connect to the session bus: %s", e.message);
            }

            ensure_backend_running ();
            refresh ();
        }

        public override Gtk.Widget get_display_widget () {
            return display_widget;
        }

        public override Gtk.Widget? get_widget () {
            return content;
        }

        public override void opened () {
            refresh ();
        }

        public override void closed () {
        }

        private void ensure_backend_running () {
            if (backend_has_owner () || backend_start_requested) {
                return;
            }

            backend_start_requested = true;
            string? executable = Environment.find_program_in_path (APP_ID);
            if (executable == null) {
                warning ("EOS Connect executable was not found on PATH; device status will be unavailable.");
                return;
            }

            try {
                string[] arguments = { executable, "--indicator-background", null };
                Pid child_pid;
                Process.spawn_async (
                    null,
                    arguments,
                    null,
                    SpawnFlags.SEARCH_PATH,
                    null,
                    out child_pid);
            } catch (Error e) {
                warning ("Unable to start the EOS Connect background service: %s", e.message);
            }
        }

        private bool backend_has_owner () {
            if (bus == null) {
                return false;
            }

            try {
                Variant reply = bus.call_sync (
                    "org.freedesktop.DBus",
                    "/org/freedesktop/DBus",
                    "org.freedesktop.DBus",
                    "NameHasOwner",
                    new Variant ("(s)", APP_ID),
                    new VariantType ("(b)"),
                    DBusCallFlags.NONE,
                    1000);
                return reply.get_child_value (0).get_boolean ();
            } catch (Error e) {
                warning ("Unable to check whether the EOS Connect service is running: %s", e.message);
                return false;
            }
        }

        private void refresh () {
            foreach (Gtk.Widget child in content.get_children ()) {
                content.remove (child);
            }

            Variant devices = settings.get_value ("indicator-devices");
            string preferred_device_id = settings.get_string ("indicator-device-id");
            size_t connected_devices = 0;
            bool device_shown = false;

            for (size_t i = 0; i < devices.n_children (); i++) {
                Variant row = devices.get_child_value (i);
                string device_id = row.get_child_value (0).get_string ();
                string original_name = row.get_child_value (1).get_string ();
                string display_name = row.get_child_value (2).get_string ();
                double battery_level = row.get_child_value (3).get_double ();
                bool charging = row.get_child_value (4).get_boolean ();
                bool paired = row.get_child_value (5).get_boolean ();
                bool active = row.get_child_value (6).get_boolean ();
                bool telephony = row.get_child_value (7).get_boolean ();
                bool sharing = row.get_child_value (8).get_boolean ();
                bool find_my_phone = row.get_child_value (9).get_boolean ();

                // Only show paired devices that are actually connected.
                if (!active || !paired) {
                    continue;
                }

                // The indicator shows a single device. If one is selected in
                // Settings, show only that device; otherwise show the first one.
                if (preferred_device_id != "") {
                    if (device_id != preferred_device_id) {
                        continue;
                    }
                } else if (device_shown) {
                    continue;
                }

                device_shown = true;
                connected_devices++;
                content.pack_start (
                    make_device_section (
                        device_id,
                        display_name != "" ? display_name : original_name,
                        battery_level,
                        charging,
                        paired,
                        telephony,
                        sharing,
                        find_my_phone),
                    false,
                    false,
                    0);
            }

            // Only keep the panel icon when there is a connected device to show.
            visible = connected_devices > 0;
            content.show_all ();
        }

        private Gtk.Widget make_device_section (
            string device_id,
            string device_name,
            double battery_level,
            bool charging,
            bool paired,
            bool telephony,
            bool sharing,
            bool find_my_phone
        ) {
            var section = new Gtk.Box (Gtk.Orientation.VERTICAL, 6);
            var name_label = new Gtk.Label (device_name);
            name_label.halign = Gtk.Align.START;
            name_label.get_style_context ().add_class ("heading");
            section.pack_start (name_label, false, false, 0);

            string status = _("Connected");
            status += " · %.0f%%%s".printf (battery_level, charging ? " +" : "");

            var status_label = new Gtk.Label (status);
            status_label.halign = Gtk.Align.START;
            section.pack_start (status_label, false, false, 0);

            var actions = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);

            if (paired) {
                if (sharing) {
                    actions.pack_start (make_action_item (
                        _("Send files"),
                        "SendFiles",
                        new Variant ("(s)", device_id)), false, false, 0);
                }

                if (telephony) {
                    actions.pack_start (make_sms_menu_item (device_id), false, false, 0);
                    actions.pack_start (make_action_item (
                        _("Open SMS history"),
                        "OpenSms",
                        null), false, false, 0);
                }

                if (find_my_phone) {
                    actions.pack_start (make_action_item (
                        _("Find my phone"),
                        "FindMyPhone",
                        new Variant ("(s)", device_id)), false, false, 0);
                }

                actions.pack_start (make_action_item (
                    _("Unpair"),
                    "Unpair",
                    new Variant ("(s)", device_id)), false, false, 0);
            }
            section.pack_start (actions, false, false, 0);
            return section;
        }

        private Gtk.Widget make_sms_menu_item (string device_id) {
            var menu_item = new Gtk.ModelButton () {
                text = _("Send SMS"),
                xalign = 0
            };
            var popover = new Gtk.Popover (menu_item);
            var form = new Gtk.Box (Gtk.Orientation.VERTICAL, 4);
            form.margin = 8;
            form.width_request = 260;
            var number_entry = new Gtk.Entry ();
            number_entry.placeholder_text = _("Phone number");

            var message_entry = new Gtk.TextView ();
            message_entry.wrap_mode = Gtk.WrapMode.WORD_CHAR;
            message_entry.height_request = 64;
            message_entry.buffer.text = "";

            var send_button = new Gtk.Button.with_label (_("Send SMS"));
            send_button.halign = Gtk.Align.END;
            send_button.clicked.connect (() => {
                string message = message_entry.buffer.text.strip ();
                string phone_number = number_entry.text.strip ();
                if (phone_number == "" || message == "") {
                    return;
                }

                call_control (
                    "SendSms",
                    new Variant ("(sss)", device_id, phone_number, message),
                    (success) => {
                        if (success) {
                            message_entry.buffer.text = "";
                            popover.popdown ();
                        }
                    });
            });

            menu_item.clicked.connect (() => {
                popover.show_all ();
                popover.popup ();
            });

            form.pack_start (number_entry, false, false, 0);
            form.pack_start (message_entry, false, false, 0);
            form.pack_start (send_button, false, false, 0);
            popover.add (form);
            return menu_item;
        }

        private Gtk.ModelButton make_action_item (string label, string method, Variant? parameter) {
            var item = new Gtk.ModelButton () {
                text = label,
                xalign = 0
            };
            item.clicked.connect (() => call_control (method, parameter));
            return item;
        }

        private void call_control (
            string method,
            Variant? parameters,
            ActionCallback? callback = null
        ) {
            call_control_attempt (method, parameters, callback, 0);
        }

        private void call_control_attempt (
            string method,
            Variant? parameters,
            ActionCallback? callback,
            uint attempt
        ) {
            if (bus == null) {
                warning ("Cannot call EOS Connect method '%s': session bus is unavailable.", method);
                if (callback != null) {
                    callback (false);
                }
                return;
            }

            if (!backend_has_owner ()) {
                ensure_backend_running ();
                if (attempt < 20) {
                    Timeout.add (250, () => {
                        call_control_attempt (method, parameters, callback, attempt + 1);
                        return Source.REMOVE;
                    });
                } else {
                    backend_start_requested = false;
                    warning ("EOS Connect service did not start before action '%s' timed out.", method);
                    if (callback != null) {
                        callback (false);
                    }
                }
                return;
            }

            bus.call.begin (
                APP_ID,
                CONTROL_PATH,
                CONTROL_INTERFACE,
                method,
                parameters,
                null,
                DBusCallFlags.NONE,
                5000,
                null,
                (object, result) => {
                    try {
                        bus.call.end (result);
                        if (callback != null) {
                            callback (true);
                        }
                    } catch (Error e) {
                        warning ("EOS Connect action '%s' failed: %s", method, e.message);
                        if (callback != null) {
                            callback (false);
                        }
                    }
                });
        }

    }
}

public Wingpanel.Indicator? get_indicator (
    GLib.Module module,
    Wingpanel.IndicatorManager.ServerType server_type
) {
    if (server_type != Wingpanel.IndicatorManager.ServerType.SESSION) {
        return null;
    }

    var schema_source = GLib.SettingsSchemaSource.get_default ();
    if (schema_source == null) {
        warning ("The EOS Connect GSettings schema is not available.");
        return null;
    }

    var schema = schema_source.lookup (
        "com.github.gyan000.eos-connect",
        true);
    if (schema == null || !schema.has_key ("indicator-devices")) {
        warning ("The EOS Connect GSettings schema is outdated; rebuild schemas before enabling the indicator.");
        return null;
    }

    return new EOSConnectPanel.DeviceIndicator ();
}
