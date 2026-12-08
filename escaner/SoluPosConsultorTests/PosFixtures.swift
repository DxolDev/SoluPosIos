import Foundation

/// Respuestas reales de soluticgt.com/demo (2026-12-08), recortadas.
enum PosFixtures {
    /// GET index.php/items/item_search?term=806 (content-type text/html, cuerpo JSON).
    static let searchStanley = #"""
    [{"value":"76","label":"076174928068 (JUEGO DE HERRAMIENTAS 65 PZS STANLEY) - Q410.00","image":"https:\/\/soluticgt.com\/demo\/assets\/img\/item.png","category":"VEHICULOS","quantity":"100","item_number":"076174928068","subtitle":"STANLEY"}]
    """#

    /// GET index.php/items/item_search?term=maiz
    static let searchMaiz = #"""
    [{"value":"187","label":"Maiz (maiz) - Q210.00","image":"https:\/\/soluticgt.com\/demo\/assets\/img\/item.png","category":"GRANOS","quantity":"2360","item_number":null}]
    """#

    /// GET index.php/items/get_info/187 (unos 84 campos; aquí los útiles más cost_price).
    static let infoMaiz = #"""
    {"item_id":"187","name":"Maiz","category":"GRANOS","supplier_id":"3","item_number":null,"description":"","size":"","cost_price":"150.0000000000","unit_price":"210.0000000000","promo_price":null,"start_date":null,"end_date":null,"reorder_level":"0","allow_alt_description":"0","is_serialized":"0","deleted":"0","commission_percent":"0"}
    """#

    /// GET index.php/items/get_info/76 con oferta.
    static let infoStanley = #"""
    {"item_id":"76","name":"JUEGO DE HERRAMIENTAS 65 PZS STANLEY","item_number":"076174928068","cost_price":"300.0000000000","unit_price":"410.0000000000","promo_price":"380.0000000000","start_date":"2026-12-01","end_date":"2026-12-31","deleted":"0"}
    """#

    /// GET index.php/items/get_info/112: tiene imagen (main_image_id "18").
    static let infoWithImage = #"""
    {"item_id":"112","name":"Bebedero campana","item_number":"112","cost_price":"20.0000000000","unit_price":"35.0000000000","promo_price":null,"start_date":null,"end_date":null,"deleted":"0","main_image_id":"18","image_id":"18"}
    """#

    /// get_info de un id que no existe: 200 con el nombre vacío.
    static let infoMissing = #"{"item_id":"","name":"","item_number":null,"unit_price":null,"deleted":null}"#

    static let infoDeleted = #"{"item_id":"5","name":"Viejo","item_number":"5","unit_price":"1.00","deleted":"1"}"#
}
