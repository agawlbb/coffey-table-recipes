<?php
declare(strict_types=1);
require dirname(__DIR__).'/bootstrap.php';
$root=sys_get_temp_dir().'/ctr-extract-'.bin2hex(random_bytes(8)); mkdir($root,0700);
$tool=$root.'/extract';
$method=new ReflectionMethod(RecipeImportService::class,'extract');
function extractFixture(string $code): string {
    global $tool,$root,$method;
    file_put_contents($tool,'#!'.PHP_BINARY."\n<?php\n".$code); chmod($tool,0700);
    return $method->invoke(new RecipeImportService(['pdftotext'=>$tool],$root),'fixture',true);
}
try {
    $text=extractFixture('echo "Soup\\n"; fflush(STDOUT); fwrite(STDERR,str_repeat("x",100000)); usleep(50000); echo "2 cups water";');
    if (!str_contains($text,'Soup') || !str_contains($text,'2 cups water')) throw new RuntimeException('Extraction lost streamed text.');
    if (extractFixture('echo str_repeat("x",70000);')!=='') throw new RuntimeException('Oversized extraction accepted.');
    $start=microtime(true);
    if (extractFixture('fclose(STDOUT); fclose(STDERR); sleep(30);')!=='' || microtime(true)-$start>17) throw new RuntimeException('Closed-pipe child exceeded its deadline.');
    echo "Extraction stream delivery, stderr draining, output limit and closed-pipe timeout passed\n";
} finally { unlink($tool); rmdir($root); }
