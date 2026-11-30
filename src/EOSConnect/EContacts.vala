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
namespace EOSConnect {

    public class EContacts : ContactsInterface {

        private HashTable<string, E.BookClient> _source_client;

        public EContacts () {
            _source_client = new HashTable<string, E.BookClient> (str_hash, str_equal);
        }

        public override void load_contacts () {
            _open_sources.begin ();
        }

        private async void _open_sources () {
            try {
                var registry = yield new E.SourceRegistry (null);
                //registry.source_added.connect (_add_source);
                registry.list_sources (E.SOURCE_EXTENSION_ADDRESS_BOOK).foreach ((source) => {

                    E.SourceAddressBook address_book = (E.SourceAddressBook)source.get_extension (E.SOURCE_EXTENSION_ADDRESS_BOOK);

                    if(source.enabled == true) {
                        debug ("Discovered source: '%s' with backend: '%s'",
                               source.dup_display_name (),
                               address_book.dup_backend_name ());
                        _add_source (source);
                    }
                });
            } catch (GLib.Error error) {
                critical (error.message);
            }
        }

        private void _add_source (E.Source source) {
            _add_source_async.begin (source);
        }

        private async void _add_source_async (E.Source source) {
            debug ("Adding source: '%s'", source.dup_display_name ());
            try {
                var client = yield E.BookClient.connect (source, 30, null);
                _source_client.insert (source.dup_uid (), client);
            } catch (Error e) {
                warning ("Unable to open address book '%s': %s", source.dup_display_name (), e.message);
                return;
            }

            _load_source (source);

            // Idle.add (() => {
            //     _load_source (source);
            //     return false;
            // });
        }

        private void _load_source (E.Source source) {
            E.BookClient client;
            lock (_source_client) {
                client = _source_client.get (source.dup_uid ());
            }

            if (client == null) {
                return;
            }

            try {
                debug ("Loading contacts from source: '%s'", source.dup_display_name ());

                SList<E.Contact> out_contacts;
                client.get_contacts_sync ("", out out_contacts);

                foreach (E.Contact contact in out_contacts) {
                    string[] phone_numbers = {
                        contact.mobile_phone,
                        contact.primary_phone,
                        contact.home_phone,
                        contact.home_phone_2,
                        contact.business_phone,
                        contact.business_phone_2,
                        contact.other_phone,
                        contact.car_phone,
                        contact.isdn_phone,
                        contact.company_phone,
                        contact.assistant_phone,
                        contact.callback_phone
                    };
                    E.ContactPhoto contact_photo = contact.@get<E.ContactPhoto> (E.ContactField.PHOTO);

                    foreach (string phone_number in phone_numbers) {
                        if (phone_number == null || phone_number.strip () == "") {
                            continue;
                        }

                        string international_phone_number = phone_number;
                        try {
                            E.PhoneNumber e_phone_number = E.PhoneNumber.from_string (phone_number, null);
                            international_phone_number =
                                e_phone_number.to_string (E.PhoneNumberFormat.INTERNATIONAL).replace (" ", "");
                        } catch (Error e) {
                            debug ("Keeping unformatted contact number '%s': %s", phone_number, e.message);
                        }

                        Contact new_contact = new Contact (
                                         contact.full_name,
                                         international_phone_number,
                                         contact_photo == null ? "" : contact_photo.get_uri ());
                        add_contact (new_contact);
                    }
                }

            } catch (Error e) {
                warning ("Unable to load address book '%s': %s", source.dup_display_name (), e.message);
            }
        }
    }
}
