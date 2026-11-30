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
using EOSConnect;
using EOSConnect.Plugin.Widgets;
using Gee;
using MConnect;

namespace EOSConnect.Plugin.Popover {

    public class SMSNewMessageNewContact : Gtk.Popover {

        public ContactsInterface contacts_interface { get; construct; }
        public HashMap<string, Device> devices_map { get; construct; }

        private Gtk.ListBox list_box;
        private SMSTextEntry text_entry;

        public SMSNewMessageNewContact (
            Gtk.Widget? relative_to,
            ContactsInterface contacts_interface,
            HashMap<string, Device> devices_map
        ) {

            Object (
               relative_to: relative_to,
               modal: true,
               position: Gtk.PositionType.BOTTOM,
               contacts_interface: contacts_interface,
               devices_map: devices_map
           );
        }

        construct {
            height_request = 200;
            width_request = 400;

            list_box = new Gtk.ListBox ();

            text_entry = new SMSTextEntry (devices_map);
            text_entry.entrytext_view.vexpand = true;
            text_entry.message_to_send.connect ((message, device) => { send_message (message, device); });

            var main_stack = new Gtk.Stack ();
            main_stack.expand = true;
            main_stack.transition_type = Gtk.StackTransitionType.SLIDE_LEFT_RIGHT;
            main_stack.add_titled (new SelectContactStackView (contacts_interface, list_box), "select_contact_view", _("Contacts"));
            main_stack.add_titled (text_entry, "text_entry_view", _("Message"));

            var main_stackswitcher = new Gtk.StackSwitcher ();
            main_stackswitcher.set_stack (main_stack);
            main_stackswitcher.halign = Gtk.Align.CENTER;
            main_stackswitcher.homogeneous = true;

            var grid = new Gtk.Grid ();
            grid.orientation = Gtk.Orientation.VERTICAL;
            grid.margin = 5;
            grid.add (main_stackswitcher);
            grid.add (main_stack);

            add (grid);
        }

        public void update_combo_box_devices () {
            text_entry.update_combo_box_devices ();
        }

        private void send_message (string message, Device device) {
            if (message.strip () == "") {
                return;
            }

            if (device == null || !device.is_paired || !device.is_active) {
                warning ("Cannot send SMS because the selected device is unavailable.");
                return;
            }

            int count = 0;
            bool sent = false;
            list_box.@foreach (() => {
                ContactListBoxRow contact_row = (ContactListBoxRow)list_box.get_row_at_index (count++);
                if (device.has_capability_handler (TelephonyHandler.TELEPHONY) &&
                    device.is_capabality_activated (TelephonyHandler.TELEPHONY)) {
                    ((TelephonyHandler)device.get_path_capability_handler (TelephonyHandler.TELEPHONY))
                        .send_sms (device, contact_row.contact.international_phone_number, message);

                    SMSStore.instance ().add_sms (
                        device,
                        new SMS (
                            message,
                            SMS.FROM_ME,
                            SMS.FROM_TYPE_EOSCONNECT,
                            new DateTime.now_utc ()),
                        new SMSContact (
                            contact_row.contact.international_phone_number,
                            contact_row.contact.name,
                            device.id,
                            "",
                            contact_row.contact.name
                        ));
                    sent = true;
                }
            });

            if (!sent) {
                warning ("The selected device does not have active SMS support.");
            }
        }

        private class SelectContactStackView : Gtk.Box {
            private ContactsInterface contacts_interface;
            private Gtk.ListBox list_box;
            private Gtk.SearchEntry search_entry;
            private Gtk.ListStore list_store;

            public SelectContactStackView (ContactsInterface contacts_interface, Gtk.ListBox list_box) {
                this.contacts_interface = contacts_interface;
                this.list_box = list_box;

                var scrolled_window = new Gtk.ScrolledWindow (null, null);
                scrolled_window.expand = true;
                scrolled_window.hscrollbar_policy = Gtk.PolicyType.NEVER;

                list_box.margin = 5;
                list_box.selection_mode = Gtk.SelectionMode.NONE;

                scrolled_window.add (list_box);

                search_entry = new Gtk.SearchEntry ();
                search_entry.margin = 5;
                search_entry.placeholder_text = _("Search a contact or enter a phone number");

                list_store = new Gtk.ListStore (2, typeof (string), typeof (Contact));
                foreach (Contact contact in contacts_interface.contacts) {
                    add_contact_to_search (contact);
                }

                contacts_interface.contact_loaded.connect (add_contact_to_search);

                var entry_completion = new Gtk.EntryCompletion ();
                entry_completion.model = list_store;
                entry_completion.text_column = 0;
                entry_completion.popup_completion = true;

                search_entry.set_completion (entry_completion);

                entry_completion.match_selected.connect ((model, iter) => {
                    GLib.Value contact;
                    list_store.get_value (iter, 1, out contact);

                    bool insert = true;
                    int count = 0;
                    list_box.@foreach (() => {
                        ContactListBoxRow row = (ContactListBoxRow)list_box.get_row_at_index (count++);
                        if (Contact.normalize_phone_number (((Contact)contact).international_phone_number) ==
                            Contact.normalize_phone_number (row.contact.international_phone_number)) {
                            insert = false;
                        }
                    });

                    if (insert) {
                        list_box.insert (new ContactListBoxRow ((Contact)contact), -1);
                        search_entry.text = "";
                        show_all ();
                    }

                    return true;
                });

                search_entry.activate.connect (() => {
                    string entered_text = search_entry.text.strip ();
                    if (entered_text == "") {
                        return;
                    }

                    bool already_added = false;
                    int count = 0;
                    list_box.@foreach (() => {
                        ContactListBoxRow row = (ContactListBoxRow)list_box.get_row_at_index (count++);
                        if (Contact.normalize_phone_number (row.contact.international_phone_number) ==
                            Contact.normalize_phone_number (entered_text)) {
                            already_added = true;
                        }
                    });

                    if (!already_added) {
                        list_box.insert (new ContactListBoxRow (new Contact (
                            entered_text,
                            entered_text,
                            "")), -1);
                    }
                    search_entry.text = "";
                });

                var grid = new Gtk.Grid ();
                grid.margin = 5;
                grid.attach (search_entry, 0, 0, 1, 1);
                grid.attach (scrolled_window, 0, 1, 1, 2);

                add (grid);
            }

            private void add_contact_to_search (Contact contact) {
                foreach (Contact existing in contacts_interface.contacts) {
                    if (existing != contact &&
                        Contact.normalize_phone_number (existing.international_phone_number) ==
                        Contact.normalize_phone_number (contact.international_phone_number)) {
                        return;
                    }
                }

                Gtk.TreeIter iter;
                list_store.append (out iter);
                list_store.set (iter, 0, contact.name, 1, contact);
            }
        }

        private class ContactListBoxRow : Gtk.ListBoxRow {
            public Contact contact;

            public ContactListBoxRow (Contact contact) {

                this.contact = contact;

                var grid = new Gtk.Grid ();
                grid.margin = 6;
                grid.column_spacing = 6;

                var avatar = new Granite.Widgets.Avatar ();
                if (contact.photo_uri.length > 10) {
                    try {
                        var size = 32 * get_style_context ().get_scale ();
                        string? photo_path = File.new_for_uri (contact.photo_uri).get_path ();
                        if (photo_path != null) {
                            var avatar_pixbuf = new Gdk.Pixbuf.from_file_at_scale (photo_path, size, size, false);
                            avatar.pixbuf = avatar_pixbuf;
                        } else {
                            avatar.show_default (32);
                        }
                    } catch (Error e) {
                        warning ("Error: %s", e.message);
                        avatar.show_default (32);
                    }
                } else {
                    avatar.show_default (32);
                }

                var contact_name_label = new Gtk.Label (contact.name);
                contact_name_label.get_style_context ().add_class (Granite.STYLE_CLASS_H3_LABEL);
                contact_name_label.ellipsize = Pango.EllipsizeMode.END;
                contact_name_label.halign = Gtk.Align.START;
                contact_name_label.valign = Gtk.Align.START;

                var contact_phone_number = new Gtk.Label (contact.international_phone_number);
                contact_phone_number.margin_top = 2;
                contact_phone_number.use_markup = true;
                contact_phone_number.ellipsize = Pango.EllipsizeMode.END;
                contact_phone_number.halign = Gtk.Align.START;
                contact_phone_number.valign = Gtk.Align.START;

                var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
                box.pack_start (contact_phone_number, false, false, 0);

                grid.attach (avatar,             0, 0, 1, 2);
                grid.attach (contact_name_label, 1, 0, 1, 1);
                grid.attach (box,                1, 1, 1, 1);

                add (grid);

                show_all ();
            }
        }
    }
}
