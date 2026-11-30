/**
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License version 2 as
 * published by the Free Software Foundation.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License along
 * with this program; if not, write to the Free Software Foundation, Inc.,
 * 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
 *
 * AUTHORS
 * gyan000 <gyan000 (at] ijaz.fr>
 */
using EOSConnect.Plugin;
using EOSConnect.Plugin.Windows;
using EOSConnect.Widgets;
using Gee;
using MConnect;
using Unity;

namespace EOSConnect {

    public class App : Granite.Application {

        public const string APP_NAME="eos-connect";
        public const string GSETTINGS_SCHEMA_ID="com.github.gyan000.eos-connect";
        public const string GSETTINGS_SCHEMA_PATH="/com/github/gyan000/eos-connect";
        public HashMap<string, Device> devices_map;
        public ContactsInterface contacts_interface;
        private GLib.Settings main_settings;
        private SMSHistory sms_history_view;
        private MainWindow main_window;
        private LauncherEntry launcher_entry;
        private MConnectThread? mconnect_thread;
        private Thread<int>? mconnect_thread_handle;
        private bool start_hidden = false;
        private bool has_indicator_schema_key;

        public App () {
           devices_map = new HashMap<string, Device> ();
           main_settings = new GLib.Settings (GSETTINGS_SCHEMA_ID);
           has_indicator_schema_key = main_settings.settings_schema.has_key ("indicator-devices");
           if (!has_indicator_schema_key) {
               warning ("The installed GSettings schema is outdated; Wingpanel device status is disabled. Rebuild schemas with 'glib-compile-schemas data'.");
           }
        }

        construct {
            application_id = App.GSETTINGS_SCHEMA_ID;
            flags = ApplicationFlags.HANDLES_COMMAND_LINE;
            program_name = "EOS Connect";
            build_version = "0.5";
        }

        public override bool dbus_register (DBusConnection connection, string object_path) throws Error {
            if (!base.dbus_register (connection, object_path)) {
                return false;
            }

            connection.register_object (
                "/com/github/gyan000/eosconnect/indicator",
                new IndicatorControl (this));
            connection.register_object (
                "/com/github/gyan000/eosconnect/share",
                new ShareHandlerProxy ());
            return true;
        }

        public void indicator_open_sms () throws IOError {
            if (main_window == null) {
                start_hidden = false;
                activate ();
            }
            main_window.main_stack.set_visible_child_name ("sms_history_view");
            main_window.present ();
        }

        public void indicator_send_files (string device_id) throws IOError {
            Device? device = find_indicator_device (device_id);
            if (device == null || !device.is_paired || !device.is_active ||
                !device.has_capability_handler (ShareHandler.SHARE)) {
                throw new IOError.NOT_CONNECTED ("File sharing is not available for this device.");
            }

            Share? share = device.get_plugin (ShareHandler.SHARE_PKT) as Share;
            if (share == null) {
                throw new IOError.NOT_CONNECTED ("File sharing is not available for this device.");
            }

            if (main_window == null) {
                start_hidden = true;
                activate ();
            }

            Device target = device;
            Share share_plugin = share;

            // Open the picker after returning from D-Bus, and do not raise the main window.
            Idle.add (() => {
                share_plugin.parent_window = (main_window != null && main_window.visible) ? main_window : null;
                share_plugin.select_files (target);
                return Source.REMOVE;
            });
        }

        public void indicator_send_sms (string device_id, string phone_number, string message) throws IOError {
            Device? device = find_indicator_device (device_id);
            if (device == null || !device.is_paired || !device.is_active ||
                !device.has_capability_handler (TelephonyHandler.TELEPHONY) ||
                !device.is_capabality_activated (TelephonyHandler.TELEPHONY)) {
                throw new IOError.NOT_CONNECTED ("SMS is not available for this device.");
            }
            if (phone_number.strip () == "" || message.strip () == "") {
                throw new IOError.INVALID_ARGUMENT ("Enter a phone number and a message.");
            }

            var sms = new SMS (
                message,
                SMS.FROM_ME,
                SMS.FROM_TYPE_EOSCONNECT,
                new DateTime.now_utc ());
            ((TelephonyHandler)device.get_path_capability_handler (TelephonyHandler.TELEPHONY))
                .send_sms (device, phone_number, message);
            SMSStore.instance ().add_sms (
                device,
                sms,
                new SMSContact (phone_number, phone_number, device.id, "", phone_number));
        }

        public void indicator_find_my_phone (string device_id) throws IOError {
            Device? device = find_indicator_device (device_id);
            if (device == null || !device.is_paired || !device.is_active ||
                !device.has_capability_handler (FindMyPhoneHandler.FIND_MY_PHONE)) {
                throw new IOError.NOT_CONNECTED ("Find my phone is not available for this device.");
            }
            ((FindMyPhoneHandler)device.get_path_capability_handler (FindMyPhoneHandler.FIND_MY_PHONE))
                .find_my_phone (device);
        }

        public void indicator_unpair (string device_id) throws IOError {
            Device? device = find_indicator_device (device_id);
            if (device == null || !device.is_paired) {
                throw new IOError.NOT_CONNECTED ("This device is not paired.");
            }
            device.unpair.begin ();
        }

        public override void activate ()
        {
            if (main_window != null) {
                if (!start_hidden) {
                    main_window.present ();
                }
                return;
            }

            Contractor.clean_contractor_directory.begin ();
            mconnect_thread = new MConnectThread (this, devices_map, main_settings);

            launcher_entry = LauncherEntry.get_for_desktop_id (GSETTINGS_SCHEMA_ID + ".desktop");

            sms_history_view = new SMSHistory (main_settings, devices_map);
            // sms_history_view.delete_event.connect ((event) => {
            //     // sms_history_view.iconify ();
            //     return true;
            // });

            main_window = new MainWindow (this, main_settings, sms_history_view);
            main_window.show_all ();
            if (start_hidden) {
                main_window.hide ();
            }
            main_window.delete_event.connect ((event) => {
                // When from launcher menu is clicked.
                if (event.send_event == (int8)0) {
                    foreach (var device_entry in devices_map.entries) {
                        Contractor.destroy_contract (device_entry.value);
                    }
                    main_window.destroy ();
                    this.quit ();
                } else { // When close button from the main window is clicked.
                    main_window.iconify ();
                }
                return true;
            });

            init_sms_store.begin (() => {
                init_sms_history_tab.begin ();
            });


            mconnect_thread.devices_updated.connect (() => {
                Idle.add (() => {
                    update_launcher_entry.begin ();
                    main_window.update_ui (devices_map);
                    sms_history_view.update_available_device_combobox ();
                    return Source.REMOVE;
                });
            });

            mconnect_thread.devices_status_updated.connect (() => {
                Idle.add (() => {
                    update_launcher_entry.begin ();
                    sms_history_view.update_available_device_combobox ();
                    return Source.REMOVE;
                });
            });

            mconnect_thread.pairing_requested.connect ((device) => {
                Idle.add (() => {
                    var dialog = new Gtk.MessageDialog (
                        main_window,
                        Gtk.DialogFlags.MODAL,
                        Gtk.MessageType.QUESTION,
                        Gtk.ButtonsType.YES_NO,
                        _("Allow %s to pair with this computer?").printf (device.name)
                    );
                    dialog.title = _("Pairing request");
                    dialog.response.connect ((response_id) => {
                        if (response_id == Gtk.ResponseType.YES) {
                            device.accept_pairing.begin ();
                        } else {
                            device.reject_pairing.begin ();
                        }
                        dialog.destroy ();
                    });
                    dialog.show ();
                    return Source.REMOVE;
                });
            });

            shutdown.connect (() => {
                if (mconnect_thread != null) {
                    mconnect_thread.shutdown ();
                }
                if (mconnect_thread_handle != null) {
                    mconnect_thread_handle.join ();
                    mconnect_thread_handle = null;
                }
                if (has_indicator_schema_key) {
                    main_settings.set_value (
                        "indicator-devices",
                        new Variant.array (new VariantType ("(sssdbbbbbb)"), {}));
                }
            });

            mconnect_thread_handle = new Thread<int> ("MConnect Thread", mconnect_thread.run);
        }

        public override int command_line (ApplicationCommandLine command_line) {
            bool background_request = false;
            foreach (string argument in command_line.get_arguments ()) {
                if (argument == "--indicator-background") {
                    background_request = true;
                }
            }

            if (main_window == null) {
                start_hidden = background_request;
            } else if (!background_request) {
                start_hidden = false;
            }

            activate ();
            return 0;
        }

        public static int main (string[] args) {

            // Needed for mousepad protocol handler.
            Gdk.init (ref args);

            // Needed for clipboard sharing.
            Gtk.init (ref args);

            if (!Thread.supported ()) {
                error ("Cannot run without thread support.\n");
            }

             message ("Report any issues/bugs you might find to https://github.com/gyan000/EOSConnect/issues");

            var application = new App ();
            return application.run (args);
        }

        private async void init_sms_store () {
            SMSStore.instance (main_settings);
        }

        private async void init_sms_history_tab () {

            SimpleAction simple_action = new SimpleAction ("telephony-open-sms-tab", null);
            simple_action.activate.connect (() => {
                main_window.main_stack.set_visible_child_name ("sms_history_view");
            });

            this.add_action (simple_action);

            SimpleAction mute_action = new SimpleAction ("telephony-mute-call", null);
            mute_action.activate.connect (() => {
                foreach (Device device in devices_map.values) {
                    if (device.has_capability_handler (TelephonyHandler.TELEPHONY)) {
                        var handler = (TelephonyHandler)device.get_path_capability_handler (
                            TelephonyHandler.TELEPHONY);
                        handler.mute_current_call ();
                        return;
                    }
                }
            });
            this.add_action (mute_action);

            SMSStore.instance ().sms_handled.connect ( (sms) => {
                sms_history_view.update_message_ui_adding_sms (sms);
            });

            SMSStore.instance ().contacts_updated.connect ( (sms_contact_map) => {
                sms_history_view.update_ui (sms_contact_map);
            });

            SMSStore.instance ().contact_updated.connect ((sms_contact) => {
                sms_history_view.update_list_box_ui (sms_contact);
            });

            SMSStore.instance ().refresh_contact_list ();

            contacts_interface = new EContacts ();
            contacts_interface.contact_loaded.connect ((contact ) => {
                SMSStore.instance ().merge_contact (contact);
            });
            contacts_interface.load_contacts ();

            sms_history_view.contacts_interface = contacts_interface;
        }

        private async void update_launcher_entry () {
            update_indicator_devices ();

            if (launcher_entry.quicklist == null) {
                launcher_entry.quicklist =  new Dbusmenu.Menuitem ();
            }

            // Collect items to remove first to avoid modifying the list
            // while iterating over get_children() which causes a crash.
            var items_to_remove = new Gee.ArrayList<DeviceMenuitem> ();
            var devices_to_destroy = new Gee.ArrayList<Device> ();

            foreach (var device_entry in devices_map.entries) {
                bool to_add = true;
                bool to_remove = false;

                if (device_entry.value.is_paired == false || device_entry.value.is_active == false) {
                    to_remove = true;
                }


                foreach (var device_menuitem in launcher_entry.quicklist.get_children ()) {

                    if (((DeviceMenuitem)device_menuitem).id == device_entry.value.device_num) {
                        ((DeviceMenuitem)device_menuitem).update_ui ();
                        to_add = false;

                        if (to_remove == true) {
                            items_to_remove.add (((DeviceMenuitem)device_menuitem));
                            devices_to_destroy.add (device_entry.value);
                        }
                        break;
                    }
                }

                if (to_add == true && to_remove == false) {
                    launcher_entry.quicklist.child_append (
                        new DeviceMenuitem.with_device (device_entry.value, main_window));
                }

                // var device_menuitem = launcher_entry.quicklist.find_id (device_entry.value.device_num);
                // @TOCHECK This condition is not working as expected:
                // if (device_menuitem is Dbusmenu.Menuitem) {
                //     print ("\n[UPDATE DEVICE]================> %i - %s\n", device_entry.value.device_num, device_entry.value.custom_name);
                //      ((DeviceMenuitem)device_menuitem).update_ui ();
                // } else {
                //     print ("\n[ADD DEVICE]================> %i - %s\n", device_entry.value.device_num, device_entry.value.custom_name);
                //     launcher_entry.quicklist.child_append (new DeviceMenuitem.with_device (device_entry.value));
                // }
            }

            // Remove items after iteration is complete
            foreach (var item in items_to_remove) {
                launcher_entry.quicklist.child_delete (item);
            }

            // Destroy contracts for removed devices
            foreach (var dev in devices_to_destroy) {
                Contractor.destroy_contract (dev);
            }
        }

        private Device? find_indicator_device (string device_id) {
            foreach (Device device in devices_map.values) {
                if (device.id == device_id) {
                    return device;
                }
            }
            return null;
        }

        private void update_indicator_devices () {
            if (!has_indicator_schema_key) {
                return;
            }

            var builder = new VariantBuilder (new VariantType ("a(sssdbbbbbb)"));

            foreach (Device device in devices_map.values) {
                string display_name = device.custom_name.length > 0 ? device.custom_name : device.name;
                bool telephony = device.has_capability_handler (TelephonyHandler.TELEPHONY) &&
                    device.is_capabality_activated (TelephonyHandler.TELEPHONY);
                bool sharing = device.has_capability_handler (ShareHandler.SHARE);
                bool find_my_phone = device.has_capability_handler (FindMyPhoneHandler.FIND_MY_PHONE);

                builder.add (
                    "(sssdbbbbbb)",
                    device.id,
                    device.name,
                    display_name,
                    device.battery_level,
                    device.battery_charging,
                    device.is_paired,
                    device.is_active,
                    telephony,
                    sharing,
                    find_my_phone
                );
            }

            main_settings.set_value ("indicator-devices", builder.end ());
        }
    }
}
