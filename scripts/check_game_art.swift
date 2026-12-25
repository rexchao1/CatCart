// Checks the committed cat models: every part the game animates (see
// CatCart/Game/CatStage.swift), the fur shaders, and the iris picture in each
// eye. Run from the repository root: swift scripts/check_game_art.swift
import AppKit
import SceneKit

let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
// Every cat the player can pick (CatChoice in CatCart/Game/Store.swift): every part the game
// animates, the fur shaders (they must survive the save), and the iris picture
// embedded in each eye.
for model in ["cat_kitten","cat_bean","cat_ginger","cat_tux","cat_siamese","cat_fluffy"] {
    let kittenFile=try! SCNScene(url:root.appendingPathComponent("CatCart/Models/\(model).scn"),options:nil)
    guard let kitten=kittenFile.rootNode.childNode(withName:"kitten",recursively:false) else { fatalError("Missing kitten in \(model)") }
    for name in ["body","head","earL","earR","eyeL","eyeR","tail","tailTip"] {
        precondition(kitten.childNode(withName:name,recursively:true) != nil,"\(model) is missing \(name)")
    }
    var furShells=0,furSkin=0
    kitten.enumerateHierarchy { n,_ in
        for m in n.geometry?.materials ?? [] where m.shaderModifiers?[.surface] != nil {
            if n.name=="fur" { furShells+=1 } else { furSkin+=1 }
        }
    }
    precondition(furShells>=8 && furSkin>=1,"\(model) fur shaders are missing")
    for name in ["eyeL","eyeR"] {
        let eye=kitten.childNode(withName:name,recursively:true)!
        let iris=eye.geometry?.materials.contains { m in
            (m.diffuse.contents as? NSImage) != nil || (m.diffuse.contents as? Data).flatMap { NSImage(data:$0) } != nil
        } ?? false
        precondition(iris,"\(model) \(name) must carry its iris picture")
    }
    print("\(model): \(furShells) fur shell materials, iris pictures embedded")
}
print("PASS: parts, fur, and eyes on every cat")
