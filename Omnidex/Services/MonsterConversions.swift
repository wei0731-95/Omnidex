import UIKit

// MARK: - 圖片小工具

extension UIImage {
    /// 等比縮到最長邊 `maxSide`
    func resized(maxSide: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxSide else { return self }
        let scale = maxSide / longest
        let newSize = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
    }

    /// 透明背景的圖改成 PNG，其他用 JPEG，轉成 base64
    func base64(maxSide: CGFloat, quality: CGFloat = 0.72) -> String? {
        let small = resized(maxSide: maxSide)
        if let cg = small.cgImage, cg.alphaInfo != .none, cg.alphaInfo != .noneSkipLast, cg.alphaInfo != .noneSkipFirst {
            return small.pngData()?.base64EncodedString()
        }
        return small.jpegData(compressionQuality: quality)?.base64EncodedString()
    }
}

// MARK: - Monster ↔ 快照、戰鬥單位

extension Monster {
    /// 用來顯示的圖：插圖 > 內建素材 > 去背照片（解碼結果有快取）
    var displayImage: UIImage? {
        ImageStore.display(for: self).image
    }

    func snapshot(includeThumbnail: Bool = true) -> MonsterSnapshot {
        var thumbnail: String?
        if includeThumbnail, activeAssetName == nil {
            thumbnail = ImageStore.thumbnailBase64(for: self, maxSide: 256)
        }
        return MonsterSnapshot(
            id: monsterID,
            dexNumber: dexNumber,
            name: name,
            species: species,
            dexDescription: dexDescription,
            sourceLabel: sourceLabel,
            sourceName: displaySourceName,
            materialRaw: materialRaw,
            elementRaw: elementRaw,
            rarityRaw: rarityRaw,
            rarityScore: rarityScore,
            isShiny: isShiny,
            hp: hp,
            attack: attack,
            defense: defense,
            speed: speed,
            skills: skills,
            level: level,
            exp: exp,
            evolutionStage: evolutionStage,
            capturedAt: capturedAt,
            placeName: placeName,
            weatherRaw: weatherRaw,
            artAssetName: artAssetName,
            thumbnail: thumbnail
        )
    }

    func combatant() -> Combatant {
        Combatant(
            id: monsterID, name: name, species: species, element: element, material: material, rarity: rarity,
            isShiny: isShiny, level: level, stats: stats, skills: skills, artAssetName: activeAssetName,
            artData: activeImageData
        )
    }

    /// 從快照建立（收到別人送的卡、換手機還原）
    convenience init(snapshot s: MonsterSnapshot, dexNumber: Int, art: Data?, receivedFrom: String?) {
        self.init(
            dexNumber: dexNumber,
            name: s.name,
            species: s.species,
            dexDescription: s.dexDescription,
            sourceLabel: s.sourceLabel,
            sourceName: s.sourceName,
            material: s.material,
            element: s.element,
            rarity: s.rarity,
            rarityScore: s.rarityScore,
            isShiny: s.isShiny,
            stats: s.stats,
            skills: s.skills,
            artImage: art ?? s.thumbnailData,
            cutoutImage: nil,
            photo: nil,
            capturedAt: s.capturedAt,
            latitude: nil,
            longitude: nil,
            placeName: s.placeName,
            weather: s.weatherRaw.flatMap(WeatherKind.init(rawValue:))
        )
        self.monsterID = s.id
        self.level = s.level
        self.exp = s.exp
        self.evolutionStage = s.evolutionStage
        self.artAssetName = s.artAssetName
        self.receivedFrom = receivedFrom
    }
}

extension MonsterSnapshot {
    func combatant() -> Combatant {
        Combatant(
            id: id, name: name, species: species, element: element, material: material, rarity: rarity,
            isShiny: isShiny, level: level, stats: stats, skills: skills, artAssetName: artAssetName, artData: thumbnailData
        )
    }
}
