import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let desiredSize = NSSize(width: 1280, height: 720)
    self.contentViewController = flutterViewController
    self.setContentSize(desiredSize)
    self.minSize = NSSize(width: 900, height: 600)
    self.title = "Krishnaniti"
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
