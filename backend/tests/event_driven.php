<?php
declare(strict_types=1);
require dirname(__DIR__).'/bootstrap.php';

use Workerman\Worker;
use Workerman\Timer;

$root=sys_get_temp_dir().'/ctr-events-'.bin2hex(random_bytes(8));
$media=$root.'/media/recipes'; mkdir($media,0700,true);
Worker::$globalEvent=new Workerman\Events\Select();
Timer::init(Worker::$globalEvent);
function eventPhoto(string $path): void {
    $image=imagecreatetruecolor(1800,1000);
    imagefilledrectangle($image,0,0,1799,999,imagecolorallocate($image,180,40,20));
    imagepng($image,$path); imagedestroy($image);
}
function removeEventFixture(string $path): void {
    if (!is_dir($path)) { unlink($path); return; }
    foreach (scandir($path) as $name) if ($name!=='.' && $name!=='..') removeEventFixture($path.'/'.$name);
    rmdir($path);
}
try {
    $startup=str_repeat('a',48).'.png'; $published=str_repeat('b',48).'.png';
    eventPhoto($media.'/'.$startup);
    $original=hash_file('sha256',$media.'/'.$startup);
    new PhotoOptimizerWorker($media);
    // A different process's atomic publish must wake the existing worker.
    Timer::add(0.05,static function() use($media,$published): void {
        eventPhoto($media.'/upload.tmp'); rename($media.'/upload.tmp',$media.'/'.$published);
    },[],false);
    Timer::add(2.5,static fn()=>Worker::$globalEvent->stop(),[],false);
    Worker::$globalEvent->run();
    $optimizer=new RecipeImageOptimizer($media);
    if (!$optimizer->optimizedPath($startup) || !$optimizer->optimizedPath($published)) throw new RuntimeException('Startup or publish event did not optimize the photo.');
    if (hash_file('sha256',$media.'/'.$startup)!==$original) throw new RuntimeException('Original photo changed.');
    if ($optimizer->pending()!==[]) throw new RuntimeException('Completed work was not recorded.');
    echo "Photo worker startup recovery, atomic publication, completion and original preservation passed\n";
} finally { removeEventFixture($root); }
