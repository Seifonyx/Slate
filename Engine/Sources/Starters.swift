import Foundation

/// What often comes next in Franko, for as long as the keyboard hasn't learned enough from its owner. By how the word before it
/// sounds, so that 3ayez, 3ayz and 3aiz are one.
enum Starters {
    static let first = ["ana", "enta", "tab"]
    static let after: [String: [String]] = {
        var out = [String: [String]]()
        for line in list.split(separator: "\n") {
            let p = line.split(separator: ":")
            for w in p[0].split(separator: " ") { out[Franko.skeleton(String(w))] = p[1].split(separator: " ").map(String.init) }
        }
        return out
    }()
    private static let list = """
    ana:msh 3ayez kont
    enta enty:3amel fein 3ayez
    ento:fein 3amlin gayin
    howa heya:msh kan fein
    e7na:msh kona hanrou7
    msh:3aref 3ayez keda
    mesh:3aref 3ayez keda
    3ayez 3ayza:a3raf arou7 7aga
    3aref 3arfa:enta law ezay
    kont:3ayez fein ba2olak
    kan:fe 3ayez 3andy
    3amel 3amla:eh ezay
    ezayak:3amel el
    ezayek:3amla el
    el7amdolellah elhamdulillah:enta tamam
    tab:w ana eh
    tamam:ya keda awy
    ya:basha 3am rab
    in:sha2 shaa
    insha2allah inshallah:khair bokra ya
    w:ana enta law
    law:sama7t 3ayez fe
    fe:7aga eh el
    mafish:7aga moshkela 7ad
    mfish:7aga moshkela 7ad
    7aga:tany keda msh
    3andy:shoghl imti7an 7aga
    3andak:7aga shoghl wa2t
    ma3ak:fel 7a2 7aga
    ma3aya:el flos bokra
    bokra:in insha2allah el
    enaharda ennaharda:fe ana el
    embare7:kont bel ana
    delwa2ty dlw2ty:ana msh fe
    lessa:msh ma ana
    khalas:tamam ana yalla
    yalla:beena ya bye
    ha3mel:eh keda 7aga
    harou7:el bokra ana
    rou7t:el emta fein
    gay:emta delwa2ty ana
    gai:emta delwa2ty ana
    fein:enta el delwa2ty
    emta:hatigy bokra el
    leh:keda msh enta
    eh:el ra2yak da
    keda:tamam msh ana
    sabah saba7:el
    masa2:el
    masa:el
    shokran:ya gedan awy
    7abiby:ya ana 3amel
    ba7ebak ba7bk:awy ya
    wallahi walahi:ana msh el
    momken:ne2olak teb3at a3raf
    lazem:arou7 a3mel el
    3ashan 3shan:ana msh el
    b3d ba3d:keda bokra el
    kol:7aga sana youm
    kolo:tamam 7aga
    ma3lesh ma3lsh:ana ya msh
    hat:el ma3ak 7aga
    2oly 2olly:emta eh lama
    lama:arou7 tigy awsal
    """
}
