//
//  lidwake-thermal — vypíše aktuálny thermal pressure systému.
//
//  Na Apple Silicone `pmset -g therm` nevracia nič použiteľné
//  ("No thermal warning level has been recorded"), preto čítame
//  ProcessInfo.thermalState — oficiálne Apple API, funguje bez rootu.
//
//  Výstup: nominal | fair | serious | critical
//

import Foundation

switch ProcessInfo.processInfo.thermalState {
case .nominal:  print("nominal")
case .fair:     print("fair")
case .serious:  print("serious")
case .critical: print("critical")
@unknown default: print("unknown")
}
