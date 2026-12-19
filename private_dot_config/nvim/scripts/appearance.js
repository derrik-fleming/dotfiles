ObjC.import('Foundation');

function emitAppearance() {
  const style = ObjC.unwrap($.NSUserDefaults.standardUserDefaults.stringForKey('AppleInterfaceStyle'));
  const line = style === 'Dark' ? 'dark\n' : 'light\n';
  $.NSFileHandle.fileHandleWithStandardOutput.writeData($(line).dataUsingEncoding($.NSUTF8StringEncoding));
}

const observer = $.NSDistributedNotificationCenter.defaultCenter.addObserverForNameObjectQueueUsingBlock(
  'AppleInterfaceThemeChangedNotification', $(), $(), emitAppearance
);
emitAppearance();
$.NSRunLoop.currentRunLoop.run;
