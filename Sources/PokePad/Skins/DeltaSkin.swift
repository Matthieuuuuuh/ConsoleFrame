import CoreGraphics
import Foundation

/// Erreurs d'import / lecture d'un skin, avec des messages lisibles.
enum SkinError: LocalizedError, Equatable {
    case unreadableArchive(String)
    case missingInfoJSON
    case invalidInfoJSON(String)
    case noLandscapeRepresentation
    case missingAsset(String)
    case unsafeArchive

    var errorDescription: String? {
        switch self {
        case .unreadableArchive(let detail):
            return "Impossible de décompresser le fichier (\(detail)). Un .deltaskin doit être une archive zip."
        case .missingInfoJSON:
            return "Le skin ne contient pas de fichier info.json."
        case .invalidInfoJSON(let detail):
            return "Le fichier info.json est invalide : \(detail)."
        case .noLandscapeRepresentation:
            return "Ce skin n'a pas de version paysage (landscape) : il ne peut pas être utilisé en console horizontale."
        case .missingAsset(let name):
            return "L'image du skin est introuvable dans l'archive : \(name)."
        case .unsafeArchive:
            return "L'archive contient des chemins suspects et a été refusée."
        }
    }
}

/// Une représentation paysage choisie dans info.json.
struct DeltaSkinRepresentation: Equatable {
    enum Asset: Equatable {
        case pdf(String)
        case png(String)

        var fileName: String {
            switch self {
            case .pdf(let name), .png(let name): return name
            }
        }
    }

    /// Exemple : « ipad / standard / landscape ».
    let path: String
    let asset: Asset
    /// Taille de référence des coordonnées (points).
    let mappingSize: CGSize
    /// Cadre de l'écran dans le repère du skin (origine en haut à gauche, comme UIKit).
    let screenFrame: CGRect
    /// Vrai si le cadre a été déduit faute d'information dans le skin.
    let screenFrameIsDefault: Bool
}

/// Contenu utile d'un info.json de Delta.
struct DeltaSkinInfo {
    let name: String
    let identifier: String
    let gameTypeIdentifier: String
    let representations: [String: Any]

    /// Ordre de préférence : iPad d'abord, puis iPhone ; « standard » puis « edgeToEdge ».
    static let preferredOrder: [(device: String, display: String)] = [
        ("ipad", "standard"),
        ("ipad", "edgeToEdge"),
        ("iphone", "standard"),
        ("iphone", "edgeToEdge"),
    ]

    static func parse(_ data: Data) throws -> DeltaSkinInfo {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw SkinError.invalidInfoJSON("JSON illisible")
        }
        guard let root = object as? [String: Any] else {
            throw SkinError.invalidInfoJSON("la racine n'est pas un objet")
        }
        guard let representations = root["representations"] as? [String: Any] else {
            throw SkinError.invalidInfoJSON("champ « representations » absent")
        }
        let name = (root["name"] as? String) ?? "Skin sans nom"
        return DeltaSkinInfo(name: name,
                             identifier: (root["identifier"] as? String) ?? name,
                             gameTypeIdentifier: (root["gameTypeIdentifier"] as? String) ?? "",
                             representations: representations)
    }

    /// Choisit la représentation paysage la plus adaptée.
    func landscapeRepresentation() throws -> DeltaSkinRepresentation {
        var tried: [(String, String)] = Self.preferredOrder.map { ($0.device, $0.display) }
        // Puis toute autre combinaison appareil / affichage présente dans le fichier.
        for device in representations.keys.sorted() {
            guard let displays = representations[device] as? [String: Any] else { continue }
            for display in displays.keys.sorted() where display != "splitView" {
                if !tried.contains(where: { $0.0 == device && $0.1 == display }) {
                    tried.append((device, display))
                }
            }
        }

        var lastError: SkinError = .noLandscapeRepresentation
        for (device, display) in tried {
            guard let displays = representations[device] as? [String: Any],
                  let orientations = displays[display] as? [String: Any],
                  let landscape = orientations["landscape"] as? [String: Any] else { continue }
            do {
                return try Self.representation(landscape, path: "\(device) / \(display) / landscape")
            } catch let error as SkinError {
                lastError = error
            }
        }
        throw lastError
    }

    static func representation(_ dict: [String: Any], path: String) throws -> DeltaSkinRepresentation {
        guard let assets = dict["assets"] as? [String: Any] else {
            throw SkinError.invalidInfoJSON("« assets » absent pour \(path)")
        }
        let asset: DeltaSkinRepresentation.Asset
        if let pdf = assets["resizable"] as? String {
            asset = .pdf(pdf)
        } else if let png = (assets["large"] ?? assets["medium"] ?? assets["small"]) as? String {
            asset = png.lowercased().hasSuffix(".pdf") ? .pdf(png) : .png(png)
        } else {
            throw SkinError.invalidInfoJSON("aucune image (resizable, large, medium, small) pour \(path)")
        }

        guard let mapping = size(dict["mappingSize"]), mapping.width > 0, mapping.height > 0 else {
            throw SkinError.invalidInfoJSON("« mappingSize » absent ou invalide pour \(path)")
        }

        var frame: CGRect?
        if let screens = dict["screens"] as? [[String: Any]], let first = screens.first {
            frame = rect(first["outputFrame"])
        }
        if frame == nil {
            frame = rect(dict["gameScreenFrame"])
        }
        if let found = frame, found.width > 1, found.height > 1 {
            return DeltaSkinRepresentation(path: path, asset: asset, mappingSize: mapping,
                                           screenFrame: found, screenFrameIsDefault: false)
        }
        // Pas de cadre : écran 3:2 centré, le plus grand possible.
        let aspect = ReferenceScreen.size.width / ReferenceScreen.size.height
        var width = mapping.width
        var height = width / aspect
        if height > mapping.height {
            height = mapping.height
            width = height * aspect
        }
        let fallback = CGRect(x: (mapping.width - width) / 2, y: (mapping.height - height) / 2, width: width, height: height)
        return DeltaSkinRepresentation(path: path, asset: asset, mappingSize: mapping,
                                       screenFrame: fallback, screenFrameIsDefault: true)
    }

    private static func number(_ value: Any?) -> CGFloat? {
        if let number = value as? NSNumber { return CGFloat(number.doubleValue) }
        if let string = value as? String, let double = Double(string) { return CGFloat(double) }
        return nil
    }

    private static func size(_ value: Any?) -> CGSize? {
        guard let dict = value as? [String: Any],
              let width = number(dict["width"]), let height = number(dict["height"]) else { return nil }
        return CGSize(width: width, height: height)
    }

    private static func rect(_ value: Any?) -> CGRect? {
        guard let dict = value as? [String: Any],
              let x = number(dict["x"]), let y = number(dict["y"]),
              let width = number(dict["width"]), let height = number(dict["height"]) else { return nil }
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
