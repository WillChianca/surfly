import Foundation
import FirebaseFirestore
import ImageIO
import UIKit

@MainActor
final class AccountProfileService {
    private var users: CollectionReference { Firestore.firestore().collection("users") }

    func load(uid: String) async throws -> AccountProfile? {
        let snapshot = try await users.document(uid).getDocument()
        guard let data = snapshot.data() else { return nil }
        return AccountProfile(name: data["displayName"] as? String ?? "",
                              accountType: (data["accountType"] as? String).flatMap(AccountType.init(rawValue:)),
                              surfStance: (data["surfStance"] as? String).flatMap(SurfStance.init(rawValue:)),
                              photo: data["photoJPEG"] as? Data)
    }

    func save(uid: String, name: String, type: AccountType?, stance: SurfStance?, photo: Data?, creating: Bool = false) async throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 80, (photo?.count ?? 0) <= 180_000 else { throw ProfileError.invalid }
        var fields: [String: Any] = ["displayName": trimmed, "updatedAt": FieldValue.serverTimestamp(),
                                     "accountType": type.map { $0.rawValue as Any } ?? NSNull(),
                                     "surfStance": stance.map { $0.rawValue as Any } ?? NSNull(),
                                     "photoJPEG": photo.map { $0 as Any } ?? NSNull()]
        if creating { fields["createdAt"] = FieldValue.serverTimestamp() }
        try await users.document(uid).setData(fields, merge: true)
    }

    /// Store a small private avatar in the profile document, never the full photo or its EXIF metadata.
    static func avatar(from data: Data) throws -> Data {
        guard data.count <= 20_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 512
              ] as CFDictionary) else { throw ProfileError.invalidPhoto }
        let photo = UIImage(cgImage: image)
        for quality in [0.8, 0.6, 0.4] {
            if let jpeg = photo.jpegData(compressionQuality: quality), jpeg.count <= 180_000 { return jpeg }
        }
        throw ProfileError.invalidPhoto
    }
}

enum ProfileError: LocalizedError {
    case invalid, invalidPhoto
    var errorDescription: String? {
        switch self {
        case .invalid: "Use a name with 1–80 characters."
        case .invalidPhoto: "This photo could not be prepared. Choose another image smaller than 20 MB."
        }
    }
}
